//
//  DataStore.swift
//  iSpend
//

import Foundation
import SwiftData

/// Opens the app's store and puts its starting data in place.
enum DataStore {
    static let schema = Schema([ExpenseModel.self, BudgetModel.self, EditableListItem.self])

    // MARK: - Opening

    /// The stores to try, in order. Only the first uses iCloud, so a failure
    /// to set up iCloud cannot take the other two down with it.
    enum Kind: String, CaseIterable {
        case iCloud
        case localOnly
        case inMemory

        var configuration: ModelConfiguration {
            switch self {
            case .iCloud:
                return ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .automatic)
            case .localOnly:
                return ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
            case .inMemory:
                return ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            }
        }
    }

    /// Where the app keeps what is not in the store. UI tests have their own, so
    /// they never touch a person's data.
    static let defaults: UserDefaults = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--uitesting") {
            guard let defaults = UserDefaults(suiteName: uiTestDefaultsName) else {
                fatalError("Could not open the UI test defaults")
            }
            return defaults
        }
        #endif
        return .standard
    }()

    #if DEBUG
    private static let uiTestDefaultsName = "uitesting"
    #endif

    static func makeContainer() -> ModelContainer {
        #if DEBUG
        if let container = makeUITestContainer(arguments: ProcessInfo.processInfo.arguments) {
            return container
        }
        #endif
        for kind in Kind.allCases {
            do {
                return try ModelContainer(for: schema, configurations: [kind.configuration])
            } catch {
                print("SwiftData: could not open the \(kind.rawValue) store: \(error)")
            }
        }
        fatalError("Could not open any store")
    }

    #if DEBUG
    /// UI tests get a store of their own, kept between launches so they can
    /// check what was saved, and never synced.
    private static func makeUITestContainer(arguments: [String]) -> ModelContainer? {
        guard arguments.contains("--uitesting") else { return nil }
        let url = URL.applicationSupportDirectory.appending(path: "uitesting.store")
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            if arguments.contains("--uitesting-fresh") {
                defaults.removePersistentDomain(forName: uiTestDefaultsName)
                for suffix in ["", "-shm", "-wal"] where FileManager.default.fileExists(atPath: url.path + suffix) {
                    try FileManager.default.removeItem(atPath: url.path + suffix)
                }
            }
            let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Could not open the UI test store: \(error)")
        }
    }
    #endif

    // MARK: - Starting data

    /// Also what the editor shows when there are no reflections.
    static let firstReflection = String(localized: "Take a moment to reflect on this purchase.")

    /// Stored in the language the app is in when they are added. From then on
    /// they are the person's own text and stay as they are.
    static let defaultItems: [Int: [String]] = [
        CATEGORY: [
            String(localized: "Food"),
            String(localized: "Transport"),
            String(localized: "Shopping"),
            String(localized: "Entertainment"),
            String(localized: "Bills"),
            String(localized: "Other")
        ],
        MEDIATION: [
            firstReflection,
            String(localized: "Will this bring lasting value?"),
            String(localized: "Is this aligned with your goals?"),
            String(localized: "What are you feeling right now?"),
            String(localized: "Is this a need or a want?"),
            String(localized: "Would you still want this in a week?"),
            String(localized: "How will you feel about this tomorrow?"),
            String(localized: "Do you already have something like this?"),
            String(localized: "What else could you do with this money?"),
            String(localized: "What would happen if you went without it?"),
            String(localized: "Would you buy it at full price?"),
            String(localized: "How many hours of work does this cost?")
        ]
    ]

    /// Adds the default categories, reflections and budgets where there are none.
    static func addMissingDefaults(in context: ModelContext) throws {
        try allOrNothing(in: context) {
            for type in [CATEGORY, MEDIATION] {
                let existing = FetchDescriptor<EditableListItem>(predicate: #Predicate { $0.type == type })
                if try context.fetchCount(existing) == 0 { insertDefaultItems(of: type, in: context) }
            }
            try insertMissingBudgets(in: context)
        }
    }

    private static func insertDefaultItems(of type: Int, in context: ModelContext) {
        for text in defaultItems[type] ?? [] {
            context.insert(EditableListItem(text: text, type: type))
        }
    }

    private static func insertMissingBudgets(in context: ModelContext) throws {
        for type in [NECESSARY, DISCRETIONARY] {
            let existing = FetchDescriptor<BudgetModel>(predicate: #Predicate { $0.type == type })
            if try context.fetchCount(existing) == 0 {
                context.insert(BudgetModel(type: type, amount: 0))
            }
        }
    }

    // MARK: - Changing everything at once

    /// Saves everything `change` does together. If any of it fails, none of it
    /// stays behind to be saved later by something else. Earlier unsaved changes
    /// are saved first, so that undoing this one cannot take them with it.
    static func allOrNothing(in context: ModelContext, _ change: () throws -> Void) throws {
        if context.hasChanges { try context.save() }
        do {
            try change()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Puts the budgets back to how they start. They are changed, not deleted,
    /// so the screens showing them never hold a budget that is not stored.
    static func resetBudgets(in context: ModelContext) throws {
        try allOrNothing(in: context) {
            for budget in try context.fetch(FetchDescriptor<BudgetModel>()) {
                let start = BudgetModel(type: budget.type, amount: 0)
                budget.amount = start.amount
                budget.periodMap = start.periodMap
                budget.customPeriodDays = start.customPeriodDays
                budget.periodStartDate = start.periodStartDate
            }
            try insertMissingBudgets(in: context)
        }
    }

    static func resetCategoriesAndReflections(in context: ModelContext) throws {
        try allOrNothing(in: context) {
            try deleteAll(EditableListItem.self, in: context)
            insertDefaultItems(of: CATEGORY, in: context)
            insertDefaultItems(of: MEDIATION, in: context)
        }
    }

    static func resetExpenses(in context: ModelContext) throws {
        try allOrNothing(in: context) {
            try deleteAll(ExpenseModel.self, in: context)
        }
    }

    /// Adds what was read from a file, either in place of the stored expenses or
    /// beside them, without those already stored. Returns how many of each.
    static func importExpenses(
        _ file: ExpenseCSV.Import,
        replacing: Bool,
        in context: ModelContext
    ) throws -> (inserted: Int, skipped: Int) {
        var inserted = 0
        try allOrNothing(in: context) {
            if replacing {
                try deleteAll(ExpenseModel.self, in: context)
                file.expenses.forEach { context.insert($0) }
                inserted = file.expenses.count
            } else {
                inserted = try insertMissing(file.expenses, matchedOnlyByID: file.idsFromFile, in: context)
            }
        }
        return (inserted, file.expenses.count - inserted)
    }

    /// Adds the expenses that are not stored yet and returns how many that was.
    /// Each stored expense stands for one of them, so of two equal purchases
    /// one is still added when only one is stored. The caller saves.
    ///
    /// - Parameter matchedOnlyByID: Ids that identify their expense for certain,
    ///   so that an equal purchase with another id is a second purchase, unless
    ///   that one came from a file without ids.
    static func insertMissing(
        _ expenses: [ExpenseModel],
        matchedOnlyByID: Set<UUID> = [],
        in context: ModelContext
    ) throws -> Int {
        var unmatched = try context.fetch(FetchDescriptor<ExpenseModel>())
        var missing = expenses

        func pair<Key: Hashable>(
            by key: (ExpenseModel) -> Key,
            stored isCandidate: (ExpenseModel) -> Bool = { _ in true },
            new isNew: (ExpenseModel) -> Bool = { _ in true }
        ) {
            var positions: [Key: [Int]] = [:]
            for (position, stored) in unmatched.enumerated().reversed() where isCandidate(stored) {
                positions[key(stored), default: []].append(position)
            }
            var matched: Set<Int> = []
            missing.removeAll { expense in
                guard isNew(expense), let position = positions[key(expense)]?.popLast() else { return false }
                matched.insert(position)
                return true
            }
            unmatched = unmatched.enumerated().filter { !matched.contains($0.offset) }.map(\.element)
        }

        // Expenses from before ids were stored share one, which identifies none.
        let shared = Set(Dictionary(grouping: unmatched, by: \.id).filter { $0.value.count > 1 }.keys)
        let certain = matchedOnlyByID.subtracting(shared)
        func isUncertain(_ expense: ExpenseModel) -> Bool { !certain.contains(expense.id) }
        // Files without ids had no times either. What came from one is at
        // midnight with a new id, so there the id says nothing.
        func isFromOldFile(_ expense: ExpenseModel) -> Bool {
            expense.date == Calendar.current.startOfDay(for: expense.date)
        }

        pair(by: \.id, stored: { !shared.contains($0.id) }, new: { !shared.contains($0.id) })
        // Exact copies first, so that a similar purchase cannot take their place.
        pair(by: \.details, new: isUncertain)
        pair(by: \.details, stored: isFromOldFile, new: { !isFromOldFile($0) })
        pair(by: \.details, new: isFromOldFile)
        pair(by: \.purchase, new: isUncertain)
        missing.forEach { context.insert($0) }
        return missing.count
    }

    /// Saves an edited expense. If it was deleted meanwhile, as by another
    /// device, it is stored again: Done must not throw an edit away. With no
    /// edit there is nothing to keep, and the deletion stands.
    static func save(_ draft: ExpenseDraft, original: ExpenseDraft, expenseID: PersistentIdentifier?, in context: ModelContext) throws {
        try allOrNothing(in: context) {
            if let expenseID,
               let stored = try context.fetch(
                   FetchDescriptor<ExpenseModel>(predicate: #Predicate { $0.persistentModelID == expenseID })
               ).first {
                draft.apply(to: stored, original: original)
            } else if expenseID == nil || draft != original {
                let expense = ExpenseModel()
                draft.apply(to: expense)
                context.insert(expense)
            }
        }
    }

    /// Deletes one at a time: a batch delete may not reach iCloud (#62).
    private static func deleteAll<Model: PersistentModel>(_ type: Model.Type, in context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<Model>()) {
            context.delete(model)
        }
    }
}

extension ModelContext {
    /// Saves now, instead of leaving the change to an autosave that may not
    /// come before the app ends.
    func saveNow() {
        do {
            try save()
        } catch {
            print("Could not save: \(error)")
        }
    }
}
