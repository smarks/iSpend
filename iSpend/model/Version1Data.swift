//
//  Version1Data.swift
//  iSpend
//

import Foundation
import SwiftData

/// What version 1.2 and earlier left on the device. They kept everything in
/// UserDefaults, which the app no longer uses, so it has to be brought into the
/// store once or an update opens an empty app.
struct Version1Data {
    enum Key {
        static let expenses = "Items"
        static let categories = "Categories"
        static let reflections = "Mediations"
        static let necessaryBudget = "necessaryBudget"
        static let discretionaryBudget = "discretionaryBudget"
        /// Set by this version once the data above is in the store.
        static let isBroughtOver = "isVersion1DataBroughtOver"
    }

    /// A category or reflection: plain text, or an object with a name, as some
    /// builds after 1.2 had it.
    struct Label: Decodable {
        private enum CodingKeys: String, CodingKey {
            case name
        }

        let text: String

        init(from decoder: Decoder) throws {
            if let text = try? decoder.singleValueContainer().decode(String.self) {
                self.text = text
            } else {
                text = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .name)
            }
        }
    }

    /// An expense as version 1 encoded it. Builds after 1.2 added the last two.
    struct Expense: Decodable {
        /// "Necessary" or "Discretionary", in lower case in some builds after 1.2.
        enum Kind: String, Decodable {
            case necessary
            case discretionary

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                let text = try container.decode(String.self)
                guard let kind = Kind(rawValue: text.lowercased()) else {
                    throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown type \(text)")
                }
                self = kind
            }
        }

        let id: UUID
        let name: String
        let type: Kind
        let amount: Double
        let note: String
        let date: Date
        let category: Label?
        let discretionaryValue: Double?

        var model: ExpenseModel {
            let expense = ExpenseModel(
                name: name, type: type == .necessary ? NECESSARY : DISCRETIONARY, amount: amount, note: note,
                date: date, discretionaryValue: discretionaryValue ?? 0
            )
            expense.id = id
            if let category, !category.text.isEmpty { expense.category = category.text }
            // The draft fills in the priority that version 1.2 did not have.
            expense.discretionaryValue = Double(ExpenseDraft(expense).priority)
            return expense
        }
    }

    private let expenses: [Expense]
    /// Categories and reflections by list type.
    private let lists: [Int: [String]]
    /// Amounts by budget type.
    private let budgets: [Int: Double]

    /// Reads the old data. Throws when some of it cannot be read, so that the
    /// caller never takes damaged data for no data.
    init(from defaults: UserDefaults) throws {
        func read<Value: Decodable>(_ key: String) throws -> [Value] {
            // Some builds after 1.2 kept the lists as text instead of data.
            guard let data = defaults.data(forKey: key) ?? defaults.string(forKey: key).map({ Data($0.utf8) }) else {
                return []
            }
            return try JSONDecoder().decode([Value].self, from: data)
        }

        expenses = try read(Key.expenses)
        let categories: [Label] = try read(Key.categories)
        let reflections: [Label] = try read(Key.reflections)
        lists = [CATEGORY: categories.map(\.text), MEDIATION: reflections.map(\.text)]

        var budgets: [Int: Double] = [:]
        for (type, key) in [(NECESSARY, Key.necessaryBudget), (DISCRETIONARY, Key.discretionaryBudget)] {
            // Version 1 kept what was typed, only digits and points, and
            // counted text such as "1.2.3" as no budget.
            if let amount = Double(defaults.string(forKey: key) ?? ""), amount > 0, amount.isFinite {
                budgets[type] = amount
            }
        }
        self.budgets = budgets
    }

    /// Adds the old data to the store, once. The old copy stays where it is.
    ///
    /// - Parameter isStoreKept: Whether the store outlives this launch. If not,
    ///   the data is brought over again next time.
    static func bringOver(from defaults: UserDefaults, into context: ModelContext, isStoreKept: Bool) throws {
        guard !defaults.bool(forKey: Key.isBroughtOver) else { return }
        let old = try Version1Data(from: defaults)
        try DataStore.allOrNothing(in: context) { try old.add(to: context) }
        if isStoreKept { defaults.set(true, forKey: Key.isBroughtOver) }
    }

    /// Skips what the store already has, so running twice adds nothing twice.
    private func add(to context: ModelContext) throws {
        _ = try DataStore.insertMissing(expenses.map(\.model), in: context)

        for (type, newTexts) in lists {
            let items = FetchDescriptor<EditableListItem>(predicate: #Predicate { $0.type == type })
            var texts = Set(try context.fetch(items).map(\.text))
            // Old versions listed "None", which now is having no category.
            if type == CATEGORY { texts.insert(NO_CATEGORY) }
            for text in newTexts where !text.isEmpty && texts.insert(text).inserted {
                context.insert(EditableListItem(text: text, type: type))
            }
        }

        for (type, amount) in budgets {
            let budget = FetchDescriptor<BudgetModel>(predicate: #Predicate { $0.type == type })
            if let stored = try context.fetch(budget).kept {
                // An amount set in this version is newer.
                if stored.amount == 0 { stored.amount = amount }
            } else {
                context.insert(BudgetModel(type: type, amount: amount))
            }
        }
    }
}
