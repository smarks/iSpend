//
//  EditingTests.swift
//  iSpendTests
//

import CloudKit
import Foundation
import SwiftData
import Testing
@testable import iSpend

private func makeContext() throws -> ModelContext {
    let configuration = ModelConfiguration(schema: DataStore.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    return ModelContext(try ModelContainer(for: DataStore.schema, configurations: [configuration]))
}

/// Adds everything a first launch adds.
func addStartingData(to context: ModelContext) throws {
    try DataStore.addMissingBudgets(in: context)
    try DataStore.addMissingLists(in: context)
}

/// The id that sorts at `position`, so a test decides which copy is kept.
private func makeID(_ position: Int) throws -> UUID {
    try #require(UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", position)))
}

@Suite("Duplicates from another device")
struct DuplicateTests {
    private func insertItem(_ text: String, _ type: Int, id: Int, in context: ModelContext) throws {
        let item = EditableListItem(text: text, type: type)
        item.id = try makeID(id)
        context.insert(item)
    }

    private func insertBudget(_ amount: Double, period: BudgetPeriod = .monthly, id: Int, in context: ModelContext) throws {
        let budget = BudgetModel(type: NECESSARY, amount: amount)
        budget.id = try makeID(id)
        budget.budgetPeriod = period
        context.insert(budget)
    }

    @Test("One of each category and reflection stays, the same one in any order")
    func listsAreMerged() throws {
        for ids in [[1, 2, 3], [3, 2, 1], [2, 1, 3]] {
            let context = try makeContext()
            for id in ids { try insertItem("Food", CATEGORY, id: id, in: context) }
            try insertItem("Food", MEDIATION, id: 4, in: context)
            try insertItem("food", CATEGORY, id: 5, in: context)
            try insertItem("Why now?", MEDIATION, id: 6, in: context)
            try DataStore.mergeDuplicates(in: context)
            let kept = try context.fetch(FetchDescriptor<EditableListItem>()).map(\.id)
            #expect(Set(kept) == Set(try [1, 4, 5, 6].map(makeID)))
            #expect(kept.count == 4)
            #expect(!context.hasChanges)
        }
    }

    @Test("The budget somebody set wins over an untouched one, whichever is kept", arguments: [[1, 2], [2, 1]])
    func setBudgetWins(ids: [Int]) throws {
        let context = try makeContext()
        try insertBudget(500, period: .weekly, id: ids[0], in: context)
        try insertBudget(0, id: ids[1], in: context)
        context.insert(BudgetModel(type: DISCRETIONARY, amount: 0))
        try DataStore.mergeDuplicates(in: context)
        let budgets = try context.fetch(FetchDescriptor<BudgetModel>())
        #expect(budgets.count == 2)
        let necessary = try #require(budgets.first { $0.type == NECESSARY })
        #expect(necessary.id == (try makeID(ids[0])))
        #expect(necessary.amount == 500)
        #expect(necessary.budgetPeriod == .weekly)
    }

    @Test("An amount wins over only a period", arguments: [[1, 2], [2, 1]])
    func amountBeatsPeriod(ids: [Int]) throws {
        let context = try makeContext()
        try insertBudget(500, id: ids[0], in: context)
        try insertBudget(0, period: .weekly, id: ids[1], in: context)
        try DataStore.mergeDuplicates(in: context)
        #expect(try context.fetch(FetchDescriptor<BudgetModel>()).map(\.amount) == [500])
    }

    @Test("Devices that each see only some of the copies never delete the set budget")
    func partialViews() throws {
        let amounts = [1: 0.0, 2: 0, 3: 500]
        for seen in [[1, 2], [1, 3], [2, 3], [1, 2, 3]] {
            let context = try makeContext()
            for id in seen { try insertBudget(amounts[id] ?? 0, id: id, in: context) }
            try DataStore.mergeDuplicates(in: context)
            let kept = try context.fetch(FetchDescriptor<BudgetModel>()).map(\.id)
            #expect(kept == [try makeID(seen.contains(3) ? 3 : 1)])
        }
    }

    @Test("A budget that another context set meanwhile counts as set")
    @MainActor
    func setElsewhere() throws {
        let configuration = ModelConfiguration(schema: DataStore.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: DataStore.schema, configurations: [configuration])
        let shown = container.mainContext
        try insertBudget(0, id: 1, in: shown)
        try insertBudget(0, id: 2, in: shown)
        try shown.save()
        let loaded = try shown.fetch(FetchDescriptor<BudgetModel>())
        #expect(loaded.map(\.amount) == [0, 0])

        let other = ModelContext(container)
        let second = try makeID(2)
        try #require(try other.fetch(FetchDescriptor<BudgetModel>()).first { $0.id == second }).amount = 500
        try other.save()

        try DataStore.mergeDuplicates(in: shown)
        #expect(try shown.fetch(FetchDescriptor<BudgetModel>()).map(\.amount) == [500])
    }

    @Test("Of two budgets that were both set, every device keeps the same one", arguments: [[1, 2], [2, 1]])
    func bothSet(ids: [Int]) throws {
        let context = try makeContext()
        for id in ids { try insertBudget(Double(id) * 100, id: id, in: context) }
        #expect(try context.fetch(FetchDescriptor<BudgetModel>()).kept?.amount == 100)
        try DataStore.mergeDuplicates(in: context)
        #expect(try context.fetch(FetchDescriptor<BudgetModel>()).map(\.amount) == [100])
    }

    @Test("Copies with one id between them all stay, since devices could delete different ones")
    func sharedIDsStay() throws {
        let context = try makeContext()
        for id in [1, 1, 2] { try insertItem("Food", CATEGORY, id: id, in: context) }
        try DataStore.mergeDuplicates(in: context)
        #expect(try context.fetch(FetchDescriptor<EditableListItem>()).map(\.id) == [makeID(1), makeID(1)])
    }
}

@Suite("Changing a list")
struct ListChangeTests {
    private let others = ["Food", "Travel"]

    @Test("A text that is blank or in the list already is refused", arguments: [
        ("", Message.listTextMissing), ("  ", .listTextMissing), ("food", .listTextTaken), (" Food ", .listTextTaken)
    ])
    func refused(text: String, problem: Message) {
        for type in [CATEGORY, MEDIATION] {
            #expect(DataStore.problem(withListText: text, type: type, beside: others) == problem)
        }
    }

    @Test("Only a category cannot take the name for having none")
    func noneIsReserved() {
        #expect(DataStore.problem(withListText: "none", type: CATEGORY, beside: others) == .listTextNone)
        #expect(DataStore.problem(withListText: "none", type: MEDIATION, beside: others) == nil)
        #expect(DataStore.problem(withListText: "Pets", type: CATEGORY, beside: others) == nil)
    }

    @Test("Renaming a category renames it in its expenses, and in no others")
    func expensesFollow() throws {
        let context = try makeContext()
        let food = EditableListItem(text: "Food", type: CATEGORY)
        context.insert(food)
        for (name, category) in [("Bread", "Food"), ("Bus", "Transport"), ("Gift", NO_CATEGORY)] {
            context.insert(ExpenseModel(name: name, amount: 1, category: category))
        }
        try DataStore.rename(food, to: "Groceries", in: context)
        #expect(!context.hasChanges)
        #expect(food.text == "Groceries")
        let expenses = try context.fetch(FetchDescriptor<ExpenseModel>(sortBy: [SortDescriptor(\.name)]))
        #expect(expenses.map(\.category) == ["Groceries", "Transport", NO_CATEGORY])
    }

    @Test("Of two categories waiting for the same name, only one gets it")
    func onlyOneGetsTheName() throws {
        let context = try makeContext()
        let items = ["Transport", "Bills"].map { EditableListItem(text: $0, type: CATEGORY) }
        items.forEach(context.insert)
        context.insert(EditableListItem(text: "Food", type: MEDIATION))
        context.insert(ExpenseModel(name: "Rent", amount: 1, category: "Bills"))
        #expect(try DataStore.rename(items[0], to: "Food", in: context))
        #expect(try !DataStore.rename(items[1], to: "food", in: context))
        #expect(items.map(\.text) == ["Food", "Bills"])
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.category) == ["Bills"])
    }

    @Test("Renaming a listed None gives no expense a category")
    func listedNone() throws {
        let context = try makeContext()
        let none = EditableListItem(text: NO_CATEGORY, type: CATEGORY)
        context.insert(none)
        context.insert(ExpenseModel(name: "Bread", amount: 1))
        try DataStore.rename(none, to: "Pets", in: context)
        #expect(none.text == "Pets")
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.category) == [NO_CATEGORY])
    }

    @Test("An accent stored in another form is the same category")
    func accents() throws {
        let context = try makeContext()
        let cafe = EditableListItem(text: "Caf\u{E9}", type: CATEGORY)
        context.insert(cafe)
        context.insert(ExpenseModel(name: "Tea", amount: 1, category: "Cafe\u{301}"))
        try DataStore.rename(cafe, to: "Drinks", in: context)
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.category) == ["Drinks"])
    }

    @Test("A rename from another device shows, unless something was typed")
    func remoteRename() throws {
        let context = try makeContext()
        let item = EditableListItem(text: "Food", type: CATEGORY)
        context.insert(item)
        try context.save()
        var unsaved = UnsavedTexts()
        unsaved[item] = "Food "
        try unsaved.save(item, in: context)
        unsaved[item] = "Meals"
        unsaved[item] = "Food"
        #expect(!unsaved.contains(item), "Nothing is left of what was put back")
        item.text = "Groceries"
        #expect(unsaved[item] == "Groceries" && !unsaved.contains(item))

        unsaved[item] = "Meals"
        item.text = "Food"
        #expect(unsaved[item] == "Meals")
        try unsaved.save(item, in: context)
        #expect(item.text == "Meals" && !unsaved.contains(item))
        item.text = "Groceries"
        #expect(unsaved[item] == "Groceries", "What was saved is not typed any more")
    }

    @Test("Saving all of them lets one have the name that another gives up")
    func nameGivenUp() throws {
        let context = try makeContext()
        let items = ["Food", "Bills", "Pets"].map { EditableListItem(text: $0, type: CATEGORY) }
        items.forEach(context.insert)
        try context.save()
        var unsaved = UnsavedTexts()
        for (item, text) in zip(items, ["Bills", "Rent", "rent"]) { unsaved[item] = text }
        try unsaved.save(items, in: context)
        #expect(items.map(\.text) == ["Bills", "Rent", "Pets"])
        #expect(items.map(unsaved.contains) == [false, false, true])
    }

    @Test("A refused text stays, and one for an item that is gone does not count")
    func refusedStays() throws {
        let context = try makeContext()
        let items = ["Food", "Bills"].map { EditableListItem(text: $0, type: CATEGORY) }
        items.forEach(context.insert)
        try context.save()
        var unsaved = UnsavedTexts()
        unsaved[items[0]] = "bills"
        try unsaved.save(items[0], in: context)
        #expect(items[0].text == "Food" && unsaved[items[0]] == "bills" && unsaved.contains(items[0]))
        try DataStore.delete([items[0]], in: context)
        #expect(!unsaved.contains(items[0]))
        try unsaved.save(items[0], in: context)
        #expect(try context.fetch(FetchDescriptor<EditableListItem>()).map(\.text) == ["Bills"])
    }

    @Test("Renaming a reflection leaves the expenses alone")
    func reflectionsHaveNoExpenses() throws {
        let context = try makeContext()
        let reflection = EditableListItem(text: "Food", type: MEDIATION)
        context.insert(reflection)
        context.insert(ExpenseModel(name: "Bread", amount: 1, category: "Food"))
        try DataStore.rename(reflection, to: "Why now?", in: context)
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.category) == ["Food"])
    }
}

@Suite("Starting data with iCloud")
@MainActor
struct StartingDataTests {
    /// Long enough that no test sees it pass.
    private let never: Duration = .seconds(3600)

    private func texts(_ type: Int, in context: ModelContext) throws -> [String] {
        try context.fetch(FetchDescriptor<EditableListItem>(predicate: #Predicate { $0.type == type })).map(\.text)
    }

    @Test("Without iCloud everything is there at once")
    func notSynced() throws {
        let context = try makeContext()
        let startingData = StartingData(context: context, isSynced: false, problems: AppProblems())
        #expect(!startingData.isWaitingForLists)
        #expect(try texts(CATEGORY, in: context).count == 6)
        #expect(try texts(MEDIATION, in: context).count == 12)
        #expect(try context.fetchCount(FetchDescriptor<BudgetModel>()) == 2)
    }

    @Test("Lists that iCloud delivers are kept as they are, in any language")
    func listsArrive() throws {
        let context = try makeContext()
        let startingData = StartingData(context: context, isSynced: true, patience: never, problems: AppProblems())
        #expect(startingData.isWaitingForLists)
        #expect(try texts(CATEGORY, in: context).isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<BudgetModel>()) == 2, "The main screen needs these at once")

        context.insert(EditableListItem(text: "Alimentation", type: CATEGORY))
        context.insert(EditableListItem(text: "Why now?", type: MEDIATION))
        startingData.handle(.received)
        #expect(try texts(CATEGORY, in: context) == ["Alimentation"])
        #expect(try texts(MEDIATION, in: context) == ["Why now?"])
        #expect(!startingData.isWaitingForLists)
    }

    @Test("When iCloud has nothing or cannot be reached, the lists are added", arguments: [
        StartingData.SyncStep.received, .failed
    ])
    func nothingArrives(step: StartingData.SyncStep) throws {
        let context = try makeContext()
        let startingData = StartingData(context: context, isSynced: true, patience: never, problems: AppProblems())
        startingData.handle(step)
        startingData.handle(step)
        #expect(try texts(CATEGORY, in: context).count == 6)
        #expect(try texts(MEDIATION, in: context).count == 12)
    }

    @Test("When iCloud says nothing at all, the lists are added after a while", .timeLimit(.minutes(1)))
    func patienceEnds() async throws {
        let context = try makeContext()
        let startingData = StartingData(context: context, isSynced: true, patience: .zero, problems: AppProblems())
        #expect(startingData.isWaitingForLists)
        while startingData.isWaitingForLists { try await Task.sleep(for: .milliseconds(1)) }
        #expect(try texts(CATEGORY, in: context).count == 6)
    }

    @Test("A category typed during the wait joins the starting ones")
    func addingDuringTheWait() throws {
        let context = try makeContext()
        let startingData = StartingData(context: context, isSynced: true, patience: never, problems: AppProblems())
        startingData.addListsNow()
        #expect(try DataStore.addToList("Pets", type: CATEGORY, in: context) == "Pets")
        #expect(try DataStore.addToList("food", type: CATEGORY, in: context) == "Food")
        startingData.handle(.received)
        #expect(try texts(CATEGORY, in: context).count == 7)
    }

    @Test("A list emptied later stays empty while the app is open")
    func onlyAddedOnce() throws {
        let context = try makeContext()
        let startingData = StartingData(context: context, isSynced: true, patience: never, problems: AppProblems())
        startingData.handle(.received)
        for item in try context.fetch(FetchDescriptor<EditableListItem>()) { context.delete(item) }
        startingData.handle(.received)
        #expect(try texts(CATEGORY, in: context).isEmpty)
    }

    private func empty(_ type: Int, in context: ModelContext) throws {
        let items = try context.fetch(FetchDescriptor<EditableListItem>(predicate: #Predicate { $0.type == type }))
        try DataStore.delete(items, fromListOf: type, in: context)
    }

    @Test("A list that a person emptied stays empty at the next launch, with or without iCloud", arguments: [true, false])
    func emptiedStaysEmpty(isSynced: Bool) throws {
        let context = try makeContext()
        try addStartingData(to: context)
        try empty(CATEGORY, in: context)
        let startingData = StartingData(context: context, isSynced: isSynced, patience: never, problems: AppProblems())
        #expect(!startingData.isWaitingForLists)
        startingData.handle(.received)
        #expect(try texts(CATEGORY, in: context).isEmpty)
        #expect(try texts(MEDIATION, in: context).count == 12)
    }

    @Test("A list emptied on another device is not filled when iCloud delivers that")
    func emptiedElsewhere() throws {
        let context = try makeContext()
        let startingData = StartingData(context: context, isSynced: true, patience: never, problems: AppProblems())
        #expect(startingData.isWaitingForLists)
        context.insert(EditableListItem(text: String(CATEGORY), type: EMPTIED_LIST))
        context.insert(EditableListItem(text: "Why now?", type: MEDIATION))
        startingData.handle(.received)
        #expect(!startingData.isWaitingForLists)
        #expect(try texts(CATEGORY, in: context).isEmpty)
        #expect(try texts(MEDIATION, in: context) == ["Why now?"])
    }

    @Test("Deleting some items says nothing about the list, and emptying it twice says it once")
    func markedOnce() throws {
        let context = try makeContext()
        try addStartingData(to: context)
        let first = try context.fetch(FetchDescriptor<EditableListItem>(predicate: #Predicate { $0.type == CATEGORY }))[0]
        try DataStore.delete([first], fromListOf: CATEGORY, in: context)
        #expect(try texts(EMPTIED_LIST, in: context).isEmpty)
        try empty(CATEGORY, in: context)
        context.insert(EditableListItem(text: "Pets", type: CATEGORY))
        try empty(CATEGORY, in: context)
        #expect(try texts(EMPTIED_LIST, in: context) == [String(CATEGORY)])
    }

    @Test("Two devices that empty a list leave one mark, and a reset removes it")
    func markFromTwoDevices() throws {
        let context = try makeContext()
        for _ in 1...2 { context.insert(EditableListItem(text: String(CATEGORY), type: EMPTIED_LIST)) }
        try DataStore.mergeDuplicates(in: context)
        #expect(try texts(EMPTIED_LIST, in: context).count == 1)
        try DataStore.resetCategoriesAndReflections(in: context)
        #expect(try texts(EMPTIED_LIST, in: context).isEmpty)
        #expect(try texts(CATEGORY, in: context).count == 6)
    }

    @Test("A store that iCloud emptied gets its lists again")
    func signedOut() throws {
        let context = try makeContext()
        try addStartingData(to: context)
        try empty(CATEGORY, in: context)
        // Signing out takes everything, with no person deleting anything.
        for item in try context.fetch(FetchDescriptor<EditableListItem>()) { context.delete(item) }
        try addStartingData(to: context)
        #expect(try texts(CATEGORY, in: context).count == 6)
        #expect(try texts(MEDIATION, in: context).count == 12)
    }

    @Test("Without iCloud duplicates go at launch")
    func duplicatesGoAtLaunch() throws {
        let context = try makeContext()
        for _ in 1...2 { context.insert(EditableListItem(text: "Food", type: CATEGORY)) }
        _ = StartingData(context: context, isSynced: false, problems: AppProblems())
        #expect(try texts(CATEGORY, in: context) == ["Food"])
    }

    @Test("With iCloud nothing is deleted until it has delivered, since the values may be old")
    func duplicatesGo() throws {
        let context = try makeContext()
        for _ in 1...2 { context.insert(EditableListItem(text: "Food", type: CATEGORY)) }
        context.insert(EditableListItem(text: "Why now?", type: MEDIATION))
        let startingData = StartingData(context: context, isSynced: true, patience: never, problems: AppProblems())
        for _ in 1...2 { context.insert(BudgetModel(type: NECESSARY, amount: 0)) }
        #expect(!startingData.isWaitingForLists)
        startingData.handle(.failed)
        #expect(try texts(CATEGORY, in: context) == ["Food", "Food"])
        #expect(try context.fetchCount(FetchDescriptor<BudgetModel>()) == 4)
        startingData.handle(.received)
        #expect(try context.fetchCount(FetchDescriptor<BudgetModel>()) == 2)
        #expect(try texts(CATEGORY, in: context) == ["Food"])
    }

    @Test("Only a finished import, or a setup that failed, counts as an answer from iCloud")
    func events() {
        #expect(StartingData.step(type: .import, hasEnded: false, succeeded: false) == nil)
        #expect(StartingData.step(type: .import, hasEnded: true, succeeded: true) == .received)
        #expect(StartingData.step(type: .import, hasEnded: true, succeeded: false) == .failed)
        #expect(StartingData.step(type: .setup, hasEnded: true, succeeded: true) == nil)
        #expect(StartingData.step(type: .setup, hasEnded: true, succeeded: false) == .failed)
        #expect(StartingData.step(type: .export, hasEnded: true, succeeded: true) == nil)
    }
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
        try addStartingData(to: context)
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
        try addStartingData(to: context)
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

    @Test("Deleting takes only what was asked for, at once")
    func deletes() throws {
        let coffee = ExpenseModel(name: "Coffee", amount: 4.5)
        let context = try store(coffee)
        context.insert(ExpenseModel(name: "Tea", amount: 3))
        try DataStore.delete([coffee], in: context)
        #expect(!context.hasChanges)
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.name) == ["Tea"])
    }

    @Test("Every problem is told, each kind once")
    @MainActor
    func problemsWait() {
        let problems = AppProblems()
        for _ in 1...2 { problems.report(.startingDataFailed, "full") }
        problems.report(.storeNotOpened)
        #expect(problems.texts == [Message.startingDataFailed.text("full"), Message.storeNotOpened.text()])
        problems.dismissFirst()
        problems.report(.startingDataFailed, "full")
        #expect(problems.texts == [Message.storeNotOpened.text()])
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

    @Test("Three times in four the reflection matches the priority", arguments: ReflectionGroup.allCases)
    func share(group: ReflectionGroup) {
        let matching = Set(Reflections.matching(group, in: texts))
        // Enough picks that missing the other eight every time cannot happen by chance.
        let below = (1...500).map { _ in Reflections.pick(for: group, from: texts, insteadOf: "", chance: 0.749) }
        #expect(matching.isSuperset(of: below))
        let above = (1...500).map { _ in Reflections.pick(for: group, from: texts, insteadOf: "", chance: 0.75) }
        #expect(!matching.isSuperset(of: above))
    }

    @Test("The one shown is replaced when there is another", arguments: [0, 0.75])
    func replacesTheShownOne(chance: Double) {
        let picks = (1...100).map { _ in
            Reflections.pick(for: .light, from: ["One", "Two"], insteadOf: "One", chance: chance)
        }
        #expect(Set(picks) == ["Two"])
        #expect(Reflections.pick(for: .light, from: ["One"], insteadOf: "One", chance: chance) == "One")
        #expect(Reflections.pick(for: .light, from: [], insteadOf: "", chance: chance) == Reflections.first)
    }

    @Test("A list without a match for the priority still replaces the one shown")
    func noMatch() {
        let light = Array(Reflections.matching(.light, in: texts).prefix(2))
        #expect(Reflections.pick(for: .pointed, from: light, insteadOf: light[0], chance: 0) == light[1])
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

@Suite("Sync status")
@MainActor
final class SyncStatusTests {
    private let suiteName = "sync-status-\(UUID().uuidString)"

    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: suiteName))
    }

    private func makeStatus(isSynced: Bool = true, account: SyncStatus.Account = .available) throws -> SyncStatus {
        SyncStatus(isSynced: isSynced, account: account, defaults: try makeDefaults())
    }

    @Test("A sync that ended well is remembered, one that only began is not")
    func remembersLastSync() throws {
        let defaults = try makeDefaults()
        let status = SyncStatus(isSynced: true, account: .available, defaults: defaults)
        #expect(status.text == Message.syncNotYet.text())
        status.record(.setup, endedAt: .now, succeeded: true)
        status.record(.import, endedAt: nil, succeeded: false)
        #expect(status.lastSync == nil && !status.hasProblem)
        let end = Date(timeIntervalSince1970: 1_800_000_000)
        status.record(.import, endedAt: end, succeeded: true)
        #expect(status.lastSync == end)
        #expect(status.text == Message.syncOn.text())
        #expect(SyncStatus(isSynced: true, defaults: defaults).lastSync == end)
    }

    @Test("A problem stays until the step that had it works")
    func problemStays() throws {
        let status = try makeStatus()
        status.record(.export, endedAt: .now, succeeded: false, error: CKError(.quotaExceeded))
        status.record(.import, endedAt: .now, succeeded: true)
        #expect(status.text == Message.syncStorageFull.text())
        status.record(.export, endedAt: .now, succeeded: true)
        #expect(!status.hasProblem && status.text == Message.syncOn.text())
    }

    @Test("What stops every step is over once another step has worked", arguments: [
        (CKError.Code.networkFailure, Message.syncUnreachable), (.notAuthenticated, .syncSignIn)
    ])
    func reachedAgain(code: CKError.Code, message: Message) throws {
        let status = try makeStatus()
        status.record(.export, endedAt: .now, succeeded: false, error: CKError(code))
        status.record(.setup, endedAt: .now, succeeded: true)
        #expect(status.text == message.text(), "The setup can work without a connection")
        status.record(.import, endedAt: .now, succeeded: true)
        #expect(!status.hasProblem && status.text == Message.syncOn.text())
    }

    @Test("Of several problems, the one that keeps others from being solved is said first")
    func severalProblems() throws {
        let status = try makeStatus()
        status.record(.import, endedAt: .now, succeeded: false, error: CKError(.networkFailure))
        #expect(status.text == Message.syncUnreachable.text())
        status.record(.export, endedAt: .now, succeeded: false, error: CKError(.quotaExceeded))
        #expect(status.text == Message.syncStorageFull.text())
        status.record(.setup, endedAt: .now, succeeded: false, error: CKError(.accountTemporarilyUnavailable))
        #expect(status.text == Message.syncSignIn.text())
    }

    @Test("Each state of the account is said as it is", arguments: [
        (CKAccountStatus.available, Message.syncNotYet), (.temporarilyUnavailable, .syncSignIn),
        (.noAccount, .syncOff), (.restricted, .syncOff), (.couldNotDetermine, .syncOff)
    ])
    func accounts(state: CKAccountStatus, message: Message) throws {
        let status = try makeStatus(account: SyncStatus.Account(state))
        #expect(status.text == message.text())
        #expect(status.isAvailable == (state == .available))
    }

    @Test("An account that is not known yet is not called off")
    func accountNotKnown() throws {
        #expect(try makeStatus(account: .checking).text == Message.syncChecking.text())
        #expect(try makeStatus(account: .unknown(problem: "No answer.")).text == Message.syncError.text("No answer."))
    }

    @Test("A setup problem is over once anything is sent or received")
    func setupProblemEnds() throws {
        let status = try makeStatus()
        status.record(.setup, endedAt: .now, succeeded: false, error: CKError(.notAuthenticated))
        #expect(status.text == Message.syncSignIn.text())
        status.record(.import, endedAt: .now, succeeded: true)
        #expect(!status.hasProblem)
    }

    @Test("Each kind of problem is said in words")
    func kindsOfProblem() throws {
        let status = try makeStatus()
        let full = CKError(.partialFailure, userInfo: [CKPartialErrorsByItemIDKey: ["record": CKError(.quotaExceeded)]])
        let wrapped = NSError(domain: NSCocoaErrorDomain, code: 134_410, userInfo: [NSUnderlyingErrorKey: CKError(.networkFailure)])
        let other = NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Something else."])
        for (error, text) in [
            (full as NSError, Message.syncStorageFull.text()),
            (wrapped, Message.syncUnreachable.text()),
            (other, Message.syncFailed.text("Something else."))
        ] {
            status.record(.export, endedAt: .now, succeeded: false, error: error)
            #expect(status.text == text)
        }
    }

    @Test("Without a synced store or an account, sync is off")
    func off() throws {
        #expect(try makeStatus(isSynced: false).text == Message.syncOff.text())
        #expect(try !makeStatus(isSynced: false).isAvailable)
        #expect(try makeStatus(account: .unavailable).text == Message.syncOff.text())
    }

    @Test("Opening any store but the synced one is said at launch")
    func openingProblems() {
        #expect(DataStore.Kind.allCases.map(\.problem) == [nil, .syncNotOpened, .storeNotOpened])
    }
}

@Suite("Expense table")
struct ExpenseTableTests {
    @Test("Rows stack once the text is too large for the columns")
    func stacks() {
        #expect(!ExpenseModelView.isStacked(.xLarge, .compact))
        #expect(ExpenseModelView.isStacked(.xxLarge, .compact))
        #expect(!ExpenseModelView.isStacked(.xxxLarge, .regular), "An iPad has room")
        #expect(ExpenseModelView.isStacked(.accessibility1, .regular))
        #expect(!ExpenseModelView.isStacked(.large, nil))
    }
}

@Suite("Budget days")
struct BudgetDaysTests {
    private func custom(_ days: Int, from start: Date) -> BudgetModel {
        let budget = BudgetModel(type: NECESSARY, amount: 0)
        budget.budgetPeriod = .custom
        budget.customPeriodDays = days
        budget.periodStartDate = start
        return budget
    }

    @Test("Periods are the same when their days are, whatever the time of day")
    func sameDays() {
        let today = Calendar.current.startOfDay(for: Date())
        let early = custom(10, from: today)
        #expect(early.coversSameDays(as: custom(10, from: today.addingTimeInterval(1))))
        #expect(!early.coversSameDays(as: custom(11, from: today)))
        #expect(!early.coversSameDays(as: BudgetModel(type: DISCRETIONARY, amount: 0)))
    }

    @Test("Periods of one and two years do not read the same")
    func longPeriods() {
        let today = Calendar.current.startOfDay(for: Date())
        #expect(custom(365, from: today).periodLabel != custom(730, from: today).periodLabel)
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
