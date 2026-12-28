//
//  Version1DataTests.swift
//  iSpendTests
//

import Foundation
import SwiftData
import Testing
@testable import iSpend

/// Each test has its own UserDefaults, filled the way version 1.2 filled it.
@Suite("Data from version 1")
final class Version1DataTests {
    private let suiteName = "Version1DataTests-\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let context: ModelContext

    /// Written out by hand, as version 1.2 stored it, so that a change to our
    /// own types cannot change the test data along with them.
    private static let expenses = """
    [{"id":"6F9619FF-8B86-4D01-B42D-00CF4FC964FF","name":"Rent","type":"Necessary",\
    "amount":900.5,"note":"March","date":731289600},\
    {"id":"7F9619FF-8B86-4D01-B42D-00CF4FC964FF","name":"Cinema","type":"Discretionary",\
    "amount":12,"note":"","date":731376000}]
    """

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        let configuration = ModelConfiguration(
            schema: DataStore.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
        )
        context = ModelContext(try ModelContainer(for: DataStore.schema, configurations: [configuration]))
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func fillDefaults() {
        defaults.set(Data(Self.expenses.utf8), forKey: "Items")
        defaults.set(Data(#"["Do I need it?"]"#.utf8), forKey: "Mediations")
        defaults.set("1200", forKey: "necessaryBudget")
        defaults.set("150.75", forKey: "discretionaryBudget")
    }

    private func start(isStoreKept: Bool = true) throws {
        try Version1Data.bringOver(from: defaults, into: context, isStoreKept: isStoreKept)
        try addStartingData(to: context)
    }

    private func storedExpenses() throws -> [ExpenseModel] {
        try context.fetch(FetchDescriptor<ExpenseModel>(sortBy: [SortDescriptor(\.date)]))
    }

    private func budget(_ type: Int) throws -> Double? {
        let budgets = try context.fetch(FetchDescriptor<BudgetModel>()).filter { $0.type == type }
        #expect(budgets.count == 1)
        return budgets.first?.amount
    }

    private func reflections() throws -> [String] {
        try context.fetch(FetchDescriptor<EditableListItem>()).filter { $0.type == MEDIATION }.map(\.text)
    }

    @Test("The None that old versions listed does not become a category")
    func listedNone() throws {
        defaults.set(Data(#"["None", "Pets"]"#.utf8), forKey: "Categories")
        try start()
        let items = try context.fetch(FetchDescriptor<EditableListItem>())
        #expect(items.filter { $0.type == CATEGORY }.map(\.text) == ["Pets"])
    }

    @Test("Everything arrives, and the old copy stays")
    func bringsEverything() throws {
        fillDefaults()
        try start()

        let expenses = try storedExpenses()
        #expect(expenses.map(\.name) == ["Rent", "Cinema"])
        #expect(expenses.map(\.amount) == [900.5, 12])
        #expect(expenses.map(\.typeMap) == [NECESSARY, DISCRETIONARY])
        #expect(expenses.map(\.discretionaryValue) == [2, 5])
        #expect(expenses.map(\.note) == ["March", ""])
        #expect(expenses.map(\.date.timeIntervalSinceReferenceDate) == [731289600, 731376000])
        #expect(try budget(NECESSARY) == 1200)
        #expect(try budget(DISCRETIONARY) == 150.75)
        #expect(try reflections() == ["Do I need it?"], "The defaults are only for someone who has none")
        #expect(defaults.data(forKey: "Items") != nil)
        #expect(!context.hasChanges)
    }

    @Test("Happens once, so a deleted expense does not come back")
    func onlyOnce() throws {
        fillDefaults()
        try start()
        try DataStore.resetExpenses(in: context)
        try start()
        #expect(try storedExpenses().isEmpty)
    }

    @Test("Running again before it was marked as done adds nothing twice")
    func nothingTwice() throws {
        fillDefaults()
        try start()
        defaults.removeObject(forKey: Version1Data.Key.isBroughtOver)
        try start()
        #expect(try storedExpenses().count == 2)
        #expect(try reflections().count == 1)
        #expect(try budget(NECESSARY) == 1200)
    }

    @Test("Not marked as done when the store is lost at the end of the launch")
    func temporaryStore() throws {
        fillDefaults()
        try start(isStoreKept: false)
        #expect(try storedExpenses().count == 2)
        #expect(!defaults.bool(forKey: Version1Data.Key.isBroughtOver))
    }

    @Test("Unreadable data is reported, adds nothing, and is tried again")
    func unreadable() throws {
        fillDefaults()
        defaults.set(Data("damaged".utf8), forKey: "Items")
        #expect(throws: DecodingError.self) { try start() }
        #expect(try storedExpenses().isEmpty)
        #expect(!defaults.bool(forKey: Version1Data.Key.isBroughtOver))

        defaults.set(Data(Self.expenses.utf8), forKey: "Items")
        try start()
        #expect(try storedExpenses().count == 2)
    }

    @Test("What this version already has is kept")
    func keepsNewerData() throws {
        fillDefaults()
        try addStartingData(to: context)
        for stored in try context.fetch(FetchDescriptor<BudgetModel>()) where stored.type == NECESSARY {
            stored.amount = 77
        }
        context.insert(ExpenseModel(
            name: "Cinema", type: DISCRETIONARY, amount: 12, date: Date(timeIntervalSinceReferenceDate: 731376000)
        ))
        try start()
        #expect(try storedExpenses().map(\.name) == ["Rent", "Cinema"])
        #expect(try budget(NECESSARY) == 77)
        #expect(try budget(DISCRETIONARY) == 150.75)
        #expect(try reflections().count == 13)
    }

    @Test("A new install gets the usual starting data")
    func newInstall() throws {
        try start()
        #expect(try storedExpenses().isEmpty)
        #expect(try reflections().count == 12)
        #expect(try budget(NECESSARY) == 0)
    }

    @Test("Budgets version 1 counted as none", arguments: ["", "0.0", "1.2.3", "."])
    func noBudget(text: String) throws {
        defaults.set(text, forKey: "necessaryBudget")
        try start()
        #expect(try budget(NECESSARY) == 0)
    }

    @Test("Formats that builds after 1.2 used for expenses", arguments: [
        (#""type":"Necessary","category":{"id":"8F9619FF-8B86-4D01-B42D-00CF4FC964FF","name":"Bills"}"#, "Bills", 2.0),
        (#""type":"necessary","category":"Food","discretionaryValue":3"#, "Food", 3),
        (#""type":"Necessary","category":"","discretionaryValue":0"#, "None", 2)
    ])
    func laterExpenses(fields: String, category: String, priority: Double) throws {
        let expense = #"[{"id":"6F9619FF-8B86-4D01-B42D-00CF4FC964FF","name":"Rent","amount":9,"note":"","#
            + #""date":731289600,\#(fields)}]"#
        defaults.set(Data(expense.utf8), forKey: "Items")
        try start()
        let stored = try #require(try storedExpenses().first)
        #expect(stored.typeMap == NECESSARY && stored.category == category && stored.discretionaryValue == priority)
    }

    @Test("Formats that builds after 1.2 used for reflections and categories")
    func laterLists() throws {
        defaults.set(Data(#"[{"id":"8F9619FF-8B86-4D01-B42D-00CF4FC964FF","name":"Wait a day"}]"#.utf8), forKey: "Mediations")
        defaults.set(#"["Pets","Travel"]"#, forKey: "Categories")
        try start()
        #expect(try reflections() == ["Wait a day"])
        let categories = try context.fetch(FetchDescriptor<EditableListItem>()).filter { $0.type == CATEGORY }
        #expect(Set(categories.map(\.text)) == ["Pets", "Travel"])
    }

    @Test("Of two equal old expenses, one is added when only one is stored")
    func equalExpenses() throws {
        let second = Self.expenses.replacingOccurrences(of: "7F96", with: "8F96")
            .replacingOccurrences(of: "Cinema", with: "Rent").replacingOccurrences(of: "Discretionary", with: "Necessary")
            .replacingOccurrences(of: "\"amount\":12", with: "\"amount\":900.5")
            .replacingOccurrences(of: "731376000", with: "731289600")
        defaults.set(Data(second.utf8), forKey: "Items")
        context.insert(ExpenseModel(name: "Rent", amount: 900.5, date: Date(timeIntervalSinceReferenceDate: 731289600)))
        try start()
        #expect(try storedExpenses().map(\.name) == ["Rent", "Rent"])
    }

    @Test("The privacy manifest is in the app and names UserDefaults")
    func privacyManifest() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        #expect(try String(contentsOf: url, encoding: .utf8).contains("NSPrivacyAccessedAPICategoryUserDefaults"))
    }
}
