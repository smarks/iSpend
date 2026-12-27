//
//  EditingTests.swift
//  iSpendTests
//

import Foundation
import SwiftData
import Testing
@testable import iSpend

private func makeContext() throws -> ModelContext {
    let configuration = ModelConfiguration(schema: DataStore.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    return ModelContext(try ModelContainer(for: DataStore.schema, configurations: [configuration]))
}

@Suite("Opening the store")
struct StoreKindTests {
    @Test("Only the first store uses iCloud, so the others work without it")
    func fallbacksAvoidICloud() {
        #expect(DataStore.Kind.allCases == [.iCloud, .localOnly, .inMemory])
        #expect(DataStore.Kind.iCloud.configuration.cloudKitContainerIdentifier != nil)
        #expect(DataStore.Kind.localOnly.configuration.cloudKitContainerIdentifier == nil)
        #expect(DataStore.Kind.inMemory.configuration.cloudKitContainerIdentifier == nil)
    }

    @Test("Local storage uses the same file, so a fallback still shows the expenses")
    func fallbackSharesTheFile() {
        #expect(DataStore.Kind.localOnly.configuration.url == DataStore.Kind.iCloud.configuration.url)
        #expect(DataStore.Kind.inMemory.configuration.isStoredInMemoryOnly)
    }
}

@Suite("Resetting data")
struct ResetTests {
    @Test("Resetting budgets keeps the same two budgets, at their starting values")
    func budgetsAreKept() throws {
        let context = try makeContext()
        try DataStore.addMissingDefaults(in: context)
        let before = try context.fetch(FetchDescriptor<BudgetModel>())
        for budget in before {
            budget.amount = 900
            budget.budgetPeriod = .custom
            budget.customPeriodDays = 10
        }
        try DataStore.resetBudgets(in: context)

        let after = try context.fetch(FetchDescriptor<BudgetModel>())
        #expect(Set(after.map(\.id)) == Set(before.map(\.id)))
        #expect(after.allSatisfy { $0.amount == 0 && $0.budgetPeriod == .monthly && $0.customPeriodDays == 30 })
        #expect(!context.hasChanges)
    }

    @Test("Resetting categories and reflections brings the original ones back at once")
    func listsComeBack() throws {
        let context = try makeContext()
        context.insert(EditableListItem(text: "Pets", type: CATEGORY))
        context.insert(EditableListItem(text: "Why?", type: MEDIATION))
        try DataStore.resetCategoriesAndReflections(in: context)

        let items = try context.fetch(FetchDescriptor<EditableListItem>())
        #expect(items.filter { $0.type == CATEGORY }.count == 6)
        #expect(items.filter { $0.type == MEDIATION }.count == 12)
        #expect(!items.contains { $0.text == "Pets" || $0.text == "Why?" })
    }

    @Test("Resetting expenses leaves the budgets and lists alone")
    func expensesOnly() throws {
        let context = try makeContext()
        try DataStore.addMissingDefaults(in: context)
        context.insert(ExpenseModel(name: "Coffee", amount: 4.5))
        try DataStore.resetExpenses(in: context)
        #expect(try context.fetchCount(FetchDescriptor<ExpenseModel>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<BudgetModel>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<EditableListItem>()) == 18)
    }
}

private struct Failure: Error {}

@Suite("All or nothing")
struct AllOrNothingTests {
    @Test("A failure does not undo an earlier change that was not saved yet")
    func failureKeepsEarlierChanges() throws {
        let expense = ExpenseModel(name: "Coffee", amount: 4.5)
        let context = try store(expense)
        expense.name = "Tea"
        #expect(throws: Failure.self) {
            try DataStore.allOrNothing(in: context) {
                expense.name = "Juice"
                throw Failure()
            }
        }
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.name) == ["Tea"])
    }

    @Test("Done with nothing edited leaves a deleted expense deleted")
    func unchangedDraftStaysDeleted() throws {
        let expense = ExpenseModel(name: "Coffee", amount: 4.5)
        let context = try store(expense)
        let expenseID = expense.persistentModelID
        let draft = ExpenseDraft(expense)
        try DataStore.resetExpenses(in: context)
        try DataStore.save(draft, original: draft, expenseID: expenseID, in: context)
        #expect(try context.fetchCount(FetchDescriptor<ExpenseModel>()) == 0)
    }

    private func store(_ expense: ExpenseModel) throws -> ModelContext {
        let context = try makeContext()
        context.insert(expense)
        try context.save()
        return context
    }

    @Test("A change that fails part way leaves nothing behind for a later save")
    func failureLeavesNothing() throws {
        let context = try store(ExpenseModel(name: "Coffee", amount: 4.5))
        #expect(throws: Failure.self) {
            try DataStore.allOrNothing(in: context) {
                for expense in try context.fetch(FetchDescriptor<ExpenseModel>()) { context.delete(expense) }
                context.insert(ExpenseModel(name: "Tea", amount: 3))
                throw Failure()
            }
        }
        try context.save()
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.name) == ["Coffee"])
    }

    @Test("Importing in place of the stored expenses")
    func importReplaces() throws {
        let context = try store(ExpenseModel(name: "Coffee", amount: 4.5))
        let count = try DataStore.importExpenses(.init(expenses: [ExpenseModel(name: "Tea", amount: 3)]), replacing: true, in: context)
        #expect(count == (1, 0))
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.name) == ["Tea"])
    }

    @Test("Importing beside the stored expenses skips the ones already there")
    func importMerges() throws {
        let date = Date()
        let context = try store(ExpenseModel(name: "Coffee", amount: 4.5, date: date))
        let count = try DataStore.importExpenses(
            .init(expenses: [ExpenseModel(name: "Coffee", amount: 4.5, date: date), ExpenseModel(name: "Tea", amount: 3)]),
            replacing: false, in: context
        )
        #expect(count == (1, 1))
        #expect(try context.fetchCount(FetchDescriptor<ExpenseModel>()) == 2)
    }

    @Test("Importing two similar purchases brings back the one that is missing", arguments: ["morning", "afternoon"])
    func importSimilar(storedNote: String) throws {
        let date = Date()
        let coffees = ["morning", "afternoon"].map { ExpenseModel(name: "Coffee", amount: 4.5, note: $0, date: date) }
        let context = try store(ExpenseModel(name: "Coffee", amount: 4.5, note: storedNote, date: date))
        let count = try DataStore.importExpenses(.init(expenses: coffees), replacing: false, in: context)
        #expect(count == (1, 1))
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.note).sorted() == ["afternoon", "morning"])
    }

    @Test("Done keeps a change that arrived while the editor was open")
    func saveKeepsOtherChanges() throws {
        let expense = ExpenseModel(name: "Coffee", amount: 4.5)
        let context = try store(expense)
        let original = ExpenseDraft(expense)
        var draft = original
        draft.note = "Large"
        expense.amount = 6
        try DataStore.save(draft, original: original, expenseID: expense.persistentModelID, in: context)
        #expect(expense.note == "Large" && expense.amount == 6)
    }

    @Test("Done changes the right expense when old ones share an id")
    func saveWithSharedID() throws {
        let rent = ExpenseModel(name: "Rent", amount: 900)
        let context = try store(rent)
        let coffee = ExpenseModel(name: "Coffee", amount: 4.5)
        let shoes = ExpenseModel(name: "Shoes", amount: 60)
        for expense in [coffee, shoes] {
            expense.id = rent.id
            context.insert(expense)
        }
        try context.save()
        for (expense, amount) in [(rent, "950"), (coffee, "5"), (shoes, "70")] {
            let original = ExpenseDraft(expense)
            var draft = original
            draft.amount.text = amount
            try DataStore.save(draft, original: original, expenseID: expense.persistentModelID, in: context)
        }
        #expect(rent.amount == 950 && coffee.amount == 5 && shoes.amount == 70)
    }

    @Test("Done stores the expense again if it was deleted meanwhile")
    func saveAfterDeletion() throws {
        let expense = ExpenseModel(name: "Coffee", amount: 4.5)
        let context = try store(expense)
        let expenseID = expense.persistentModelID
        let original = ExpenseDraft(expense)
        var draft = original
        draft.note = "Large"
        try DataStore.resetExpenses(in: context)
        try DataStore.save(draft, original: original, expenseID: expenseID, in: context)
        let stored = try context.fetch(FetchDescriptor<ExpenseModel>())
        #expect(stored.map(\.name) == ["Coffee"] && stored.first?.note == "Large" && stored.first?.amount == 4.5)
    }
}

@Suite("Expense draft")
struct ExpenseDraftTests {
    @Test("Opening an expense and changing the draft leaves the stored one alone")
    func editsStayInTheDraft() {
        let expense = ExpenseModel(name: "Coffee", type: DISCRETIONARY, amount: 4.5, discretionaryValue: 0)
        var draft = ExpenseDraft(expense)
        let original = draft
        #expect(draft == original)
        #expect(expense.discretionaryValue == 0, "Only Done may change the stored priority")
        draft.name = "Tea"
        draft.amount.text = "3"
        draft.setPriority(1)
        #expect(draft != original)
        #expect(expense.name == "Coffee" && expense.amount == 4.5 && expense.typeMap == DISCRETIONARY)
    }

    @Test("Applying a draft changes everything it holds")
    func applies() {
        let expense = ExpenseModel(name: "Coffee", amount: 4.5)
        let date = Date(timeIntervalSince1970: 1_000_000)
        var draft = ExpenseDraft(expense)
        draft.name = "Tea"
        draft.amount.text = "3"
        draft.note = "Green"
        draft.category = "Food"
        draft.date = date
        draft.setPriority(6)
        draft.apply(to: expense)
        #expect(expense.name == "Tea" && expense.amount == 3 && expense.note == "Green")
        #expect(expense.category == "Food" && expense.date == date)
        #expect(expense.discretionaryValue == 6 && expense.typeMap == DISCRETIONARY)
    }

    @Test("Needs a name and an amount", arguments: [
        ("", 10.0, false), ("Coffee", 0, false), ("Coffee", -1, false), ("Coffee", 4.5, true), ("Tip", 0.01, true)
    ])
    func canSave(name: String, amount: Double, expected: Bool) {
        #expect(ExpenseDraft(ExpenseModel(name: name, amount: amount)).canSave == expected)
    }

    @Test("Priorities 1 to 3 are necessary and 4 to 7 discretionary", arguments: ExpenseDraft.priorities)
    func priorityGroups(level: Int) {
        var draft = ExpenseDraft(ExpenseModel())
        draft.setPriority(level)
        #expect(draft.type == (level <= 3 ? NECESSARY : DISCRETIONARY))
    }

    @Test("Picking Indulgent or Don't Do It is asked about before saving", arguments: ExpenseDraft.priorities)
    func questionBeforeSaving(level: Int) {
        let original = ExpenseDraft(ExpenseModel(name: "Coffee", amount: 4.5))
        var draft = original
        draft.setPriority(level)
        let questions: [Int: LocalizedStringResource] = [6: "Are you sure?", 7: "Are you really sure?"]
        #expect(draft.questionBeforeSaving(original: original)?.key == questions[level]?.key)
    }

    @Test("A priority the expense already had is not asked about again", arguments: [6, 7])
    func noQuestionForAStoredPriority(level: Int) {
        let expense = ExpenseModel(name: "Coffee", type: DISCRETIONARY, amount: 4.5, discretionaryValue: Double(level))
        let original = ExpenseDraft(expense)
        var draft = original
        draft.name = "Tea"
        #expect(draft.questionBeforeSaving(original: original) == nil)
        draft.setPriority(level == 6 ? 7 : 6)
        #expect(draft.questionBeforeSaving(original: original) != nil, "Picking the other one asks")
    }

    @Test("Picking the level already shown stores it with its group", arguments: [
        (DISCRETIONARY, 2.0, 2, NECESSARY), (NECESSARY, 0, 2, NECESSARY), (DISCRETIONARY, 0, 5, DISCRETIONARY)
    ])
    func pickingTheShownLevel(type: Int, stored: Double, level: Int, expectedType: Int) {
        let expense = ExpenseModel(name: "Coffee", type: type, amount: 4.5, discretionaryValue: stored)
        let original = ExpenseDraft(expense)
        #expect(original.priority == level)
        var draft = original
        draft.setPriority(level)
        #expect(draft != original)
        draft.apply(to: expense, original: original)
        #expect(expense.discretionaryValue == Double(level) && expense.typeMap == expectedType)
    }

    @Test("A missing or unusable priority starts in the middle of its group", arguments: [0, 8, -Double.infinity, Double.nan])
    func startingPriority(stored: Double) {
        #expect(ExpenseDraft(ExpenseModel(type: NECESSARY, discretionaryValue: stored)).priority == 2)
        #expect(ExpenseDraft(ExpenseModel(type: DISCRETIONARY, discretionaryValue: stored)).priority == 5)
    }
}

@Suite("Reflections")
struct ReflectionsTests {
    /// Repeats the numbers it is given, so a test decides what random means.
    private struct FixedGenerator: RandomNumberGenerator {
        let value: UInt64
        mutating func next() -> UInt64 { value }
    }

    private let texts = Reflections.builtIn.map(\.text)

    @Test("Each priority has its group", arguments: zip(
        ExpenseDraft.priorities, [ReflectionGroup.light, .light, .light, .questioning, .questioning, .pointed, .pointed]
    ))
    func groups(priority: Int, group: ReflectionGroup) {
        #expect(ReflectionGroup(priority: priority) == group)
    }

    @Test("A group gets its own reflections and those the person wrote", arguments: ReflectionGroup.allCases)
    func matching(group: ReflectionGroup) {
        let own = Reflections.builtIn.filter { $0.group == group }.map(\.text)
        #expect(own.count == 4)
        #expect(Reflections.matching(group, in: texts + ["Ask my sister"]) == own + ["Ask my sister"])
    }

    @Test("Most choices match the priority, and some do not")
    func share() {
        // A low number is under the matching share, and a high one is over it.
        var low = FixedGenerator(value: 0)
        #expect(Reflections.pick(for: .pointed, from: texts, insteadOf: "", using: &low)
            == Reflections.matching(.pointed, in: texts).first)
        var high = FixedGenerator(value: .max)
        #expect(Reflections.pick(for: .light, from: texts, insteadOf: "", using: &high) == texts.last)
    }

    @Test("The one shown is replaced when there is another")
    func replacesTheShownOne() {
        var generator = SystemRandomNumberGenerator()
        for group in ReflectionGroup.allCases {
            #expect(Reflections.pick(for: group, from: ["One", "Two"], insteadOf: "One", using: &generator) == "Two")
            #expect(Reflections.pick(for: group, from: ["One"], insteadOf: "One", using: &generator) == "One")
            #expect(Reflections.pick(for: group, from: [], insteadOf: "", using: &generator) == Reflections.first)
        }
    }

    @Test("A list without a match for the priority still gives one")
    func noMatch() {
        var generator = FixedGenerator(value: 0)
        #expect(Reflections.pick(for: .pointed, from: [Reflections.first], insteadOf: "", using: &generator)
            == Reflections.first)
    }
}

@Suite("About")
struct AboutTests {
    /// Runs on the Mac too, where the icon is another kind of file.
    @Test("The app's icon loads")
    func iconLoads() throws {
        let icon = try #require(AppIconProvider.appIcon())
        #expect(icon.size.width >= 60)
    }
}

@Suite("Budget draft")
struct BudgetDraftTests {
    @Test("Changes reach the budget only when applied")
    func applies() {
        let budget = BudgetModel(type: NECESSARY, amount: 400)
        let original = BudgetDraft(budget)
        var draft = original
        draft.amount.text = "500"
        draft.period = .custom
        draft.daysText = "14"
        #expect(budget.amount == 400 && budget.budgetPeriod == .monthly)
        draft.apply(to: budget, original: original)
        #expect(budget.amount == 500 && budget.budgetPeriod == .custom && budget.customPeriodDays == 14)
    }

    @Test("The amount can be saved when the stored length is not a valid one")
    func amountAloneWithBadDays() {
        let budget = BudgetModel(type: NECESSARY, amount: 400)
        budget.budgetPeriod = .custom
        budget.customPeriodDays = 0
        let original = BudgetDraft(budget)
        var draft = original
        draft.amount.text = "500"
        draft.apply(to: budget, original: original)
        #expect(budget.amount == 500 && budget.customPeriodDays == 0)
    }

    @Test("A custom period needs from 1 to 9999 days", arguments: [
        ("1", true), ("9999", true), ("0", false), ("10000", false), ("", false), ("-3", false), ("ten", false), ("١٤", true)
    ])
    func days(text: String, isValid: Bool) {
        var draft = BudgetDraft(BudgetModel(type: NECESSARY, amount: 0))
        draft.daysText = text
        #expect(draft.canSave, "The days do not matter until the period is custom")
        draft.period = .custom
        #expect(draft.canSave == isValid)
    }
}
