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

        /// What to say at launch when this is the store that opened.
        var problem: Message? {
            switch self {
            case .iCloud: return nil
            case .localOnly: return .syncNotOpened
            case .inMemory: return .storeNotOpened
            }
        }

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

    /// The store, and what to tell the person if it is not the one they expect.
    static func makeContainer() -> (container: ModelContainer, problem: Message?) {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let container = makeUITestContainer(arguments: arguments) {
            if !container.isKept { return (container, Kind.inMemory.problem) }
            return (container, arguments.contains("--uitesting-no-icloud") ? Kind.localOnly.problem : nil)
        }
        #endif
        for kind in Kind.allCases {
            do {
                return (try ModelContainer(for: schema, configurations: [kind.configuration]), kind.problem)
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
            // As when no store on the device can be opened.
            let isLost = arguments.contains("--uitesting-in-memory")
            let configuration = isLost
                ? Kind.inMemory.configuration
                : ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            if arguments.contains("--uitesting-duplicate") {
                let context = ModelContext(container)
                for _ in 1...2 { context.insert(EditableListItem(text: "Twice", type: CATEGORY)) }
                try context.save()
                let count = try context.fetchCount(FetchDescriptor<EditableListItem>())
                precondition(count == 2, "The test needs two copies to start with")
            }
            return container
        } catch {
            fatalError("Could not open the UI test store: \(error)")
        }
    }
    #endif

    // MARK: - Starting data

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
        MEDIATION: Reflections.builtIn.map(\.text)
    ]

    /// Adds the default categories and reflections where there are none, unless a
    /// person deleted them all.
    static func addMissingLists(in context: ModelContext) throws {
        try allOrNothing(in: context) {
            for type in try missingLists(in: context) { insertDefaultItems(of: type, in: context) }
        }
    }

    /// The stored text for a category or reflection that a person typed: that of
    /// an equal one, or of a new one. The caller saves.
    static func addToList(_ text: String, type: Int, in context: ModelContext) throws -> String {
        if let existing = try items(of: type, in: context).first(where: { $0.text.caseInsensitiveCompare(text) == .orderedSame }) {
            return existing.text
        }
        context.insert(EditableListItem(text: text, type: type))
        return text
    }

    /// Why `text` cannot be in a list beside `others`, or nil if it can.
    static func problem(withListText text: String, type: Int, beside others: [String]) -> Message? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .listTextMissing }
        if type == CATEGORY, ExpenseModel.isNoCategory(text) { return .listTextNone }
        let isTaken = others.contains { $0.caseInsensitiveCompare(text) == .orderedSame }
        return isTaken ? .listTextTaken : nil
    }

    /// Changes a category or reflection. The expenses in a category, which hold
    /// its name, go along with it.
    ///
    /// - Returns: Whether the list takes the text. What a screen shows can be
    ///   older than the list, so that is settled here.
    @discardableResult
    static func rename(_ item: EditableListItem, to text: String, in context: ModelContext) throws -> Bool {
        let type = item.type
        let others = try items(of: type, in: context)
            .filter { $0 !== item }.map(\.text)
        guard problem(withListText: text, type: type, beside: others) == nil else { return false }
        try allOrNothing(in: context) {
            let old = item.text
            item.text = text
            // Old versions listed "None", which is also what expenses without a
            // category hold. Those must not get one.
            guard item.type == CATEGORY, old != NO_CATEGORY else { return }
            // Compared here since the store takes two spellings of "é" for different.
            for expense in try context.fetch(FetchDescriptor<ExpenseModel>()) where expense.category == old {
                expense.category = text
            }
        }
        return true
    }

    static func isAnyListMissing(in context: ModelContext) throws -> Bool {
        try !missingLists(in: context).isEmpty
    }

    /// The lists that wait for their starting items.
    private static func missingLists(in context: ModelContext) throws -> [Int] {
        let emptied = try items(of: EMPTIED_LIST, in: context).map(\.text)
        return try [CATEGORY, MEDIATION].filter { type in
            try !emptied.contains(String(type)) && items(of: type, in: context).isEmpty
        }
    }

    private static func items(of type: Int, in context: ModelContext) throws -> [EditableListItem] {
        try context.fetch(FetchDescriptor<EditableListItem>(predicate: #Predicate { $0.type == type }))
    }

    /// Deletes some of the items of one list. If none are left, no launch fills it again.
    static func delete(_ deleted: [EditableListItem], fromListOf type: Int, in context: ModelContext) throws {
        try allOrNothing(in: context) {
            deleted.forEach(context.delete)
            let marker = String(type)
            guard try items(of: type, in: context).isEmpty,
                  try !items(of: EMPTIED_LIST, in: context).contains(where: { $0.text == marker }) else { return }
            context.insert(EditableListItem(text: marker, type: EMPTIED_LIST))
        }
    }

    static func addMissingBudgets(in context: ModelContext) throws {
        try allOrNothing(in: context) { try insertMissingBudgets(in: context) }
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

    // MARK: - Duplicates

    /// Leaves one of each budget, and one of each category and reflection with
    /// the same text. Two devices that each added their own cause these.
    ///
    /// Which one stays depends only on the copies themselves, so that devices
    /// that see the same values keep the same one. Call it only once iCloud has
    /// delivered, since a copy with an old value can be the wrong one. Nothing marks which of two
    /// budgets that were both set is newer, so one of them is let go.
    static func mergeDuplicates(in context: ModelContext) throws {
        try allOrNothing(in: context) {
            let items = try context.fetch(FetchDescriptor<EditableListItem>())
            for copies in Dictionary(grouping: items, by: { [String($0.type), $0.text] }).values {
                deleteAllButKept(of: copies, in: context)
            }
            let budgets = try context.fetch(FetchDescriptor<BudgetModel>())
            for copies in Dictionary(grouping: budgets, by: \.type).values {
                deleteAllButKept(of: copies, in: context)
            }
        }
    }

    /// Copies that share the id of the kept one stay: no device could tell which
    /// of them another device deletes. Items stored before March 2026, when ids
    /// were added, can share one.
    private static func deleteAllButKept<Model: Duplicable>(of copies: [Model], in context: ModelContext) {
        guard let kept = copies.kept else { return }
        for copy in copies where copy.id != kept.id { context.delete(copy) }
    }

    // MARK: - Changing everything at once

    /// Saves everything `change` does together. If any of it fails, none of it
    /// stays behind to be saved later by something else. Earlier unsaved changes
    /// are saved first, so that undoing this one cannot take them with it.
    static func allOrNothing(in context: ModelContext, _ change: () throws -> Void) throws {
        try saveChanges(in: context)
        do {
            try change()
            try saveChanges(in: context)
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func saveChanges(in context: ModelContext) throws {
        guard context.hasChanges else { return }
        #if DEBUG
        // Lets a UI test see what the app does when nothing can be saved.
        if ProcessInfo.processInfo.arguments.contains("--uitesting-failing") { throw CocoaError(.fileWriteOutOfSpace) }
        #endif
        try context.save()
    }

    static func delete(_ models: [some PersistentModel], in context: ModelContext) throws {
        try allOrNothing(in: context) { models.forEach(context.delete) }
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

/// A stored value that two devices can each add for the same thing.
protocol Duplicable: PersistentModel {
    var id: UUID { get }
    /// Of several copies, the one with the highest stays.
    var worthKeeping: Int { get }
}

extension EditableListItem: Duplicable {
    var worthKeeping: Int { 0 }
}

extension BudgetModel: Duplicable {
    /// An amount somebody set counts for more than only a period, and both for
    /// more than a budget nobody has touched.
    var worthKeeping: Int {
        if amount != 0 { return 2 }
        return budgetPeriod == .monthly ? 0 : 1
    }
}

extension Collection where Element: Duplicable {
    /// The copy that stays when these are duplicates, the same on every device.
    var kept: Element? {
        self.min { (-$0.worthKeeping, $0.id.uuidString) < (-$1.worthKeeping, $1.id.uuidString) }
    }
}
