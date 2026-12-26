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

    private static let defaultItems: [Int: [String]] = [
        CATEGORY: ["Food", "Transport", "Shopping", "Entertainment", "Bills", "Other"],
        MEDIATION: [
            "Take a moment to reflect on this purchase.",
            "Will this bring lasting value?",
            "Is this aligned with your goals?"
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

    /// Adds `expenses`, either in place of the stored ones or beside them
    /// without the ones already stored. Returns how many of each there were.
    static func importExpenses(
        _ expenses: [ExpenseModel],
        replacing: Bool,
        in context: ModelContext
    ) throws -> (inserted: Int, skipped: Int) {
        var inserted = 0
        try allOrNothing(in: context) {
            if replacing {
                try deleteAll(ExpenseModel.self, in: context)
                expenses.forEach { context.insert($0) }
                inserted = expenses.count
            } else {
                inserted = try insertMissing(expenses, in: context)
            }
        }
        return (inserted, expenses.count - inserted)
    }

    /// Adds the expenses that are not stored yet and returns how many that was.
    /// Each stored expense stands for one of them, so of two equal purchases
    /// one is still added when only one is stored. The caller saves.
    static func insertMissing(_ expenses: [ExpenseModel], in context: ModelContext) throws -> Int {
        var unmatched = try context.fetch(FetchDescriptor<ExpenseModel>())
        var missing = expenses
        // Exact copies first, so that a similar purchase cannot take their place.
        for isMatch in [ExpenseModel.isCopy(of:), ExpenseModel.isSamePurchase(as:)] {
            missing.removeAll { expense in
                guard let match = unmatched.firstIndex(where: { isMatch($0)(expense) }) else { return false }
                unmatched.remove(at: match)
                return true
            }
        }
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
