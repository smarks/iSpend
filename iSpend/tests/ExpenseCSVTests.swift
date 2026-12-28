//
//  ExpenseCSVTests.swift
//  iSpendTests
//

import Foundation
import SwiftData
import Testing
@testable import iSpend

@Suite("Expense CSV")
struct ExpenseCSVTests {
    private static let oldHeader = "date,name,expenseType,amount,note,category,discretionaryValue"

    private func oldFile(_ dates: String...) -> String {
        ([Self.oldHeader] + dates.map { "\"\($0)\",\"Item\",Necessary,5.0,\"\",\"None\",0.0" }).joined(separator: "\n")
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day)))
    }

    private func calendar(_ identifier: Calendar.Identifier, _ locale: Locale) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.locale = locale
        return calendar
    }

    @Test("A file reads back the same in every region", arguments: ["en_US", "en_GB", "de_DE", "ja_JP", "ar_EG", "th_TH"])
    func roundTrip(region: String) throws {
        let original = ExpenseModel(
            name: "=SUM(A1)", type: DISCRETIONARY, amount: 0.1 + 0.2, note: "two\nlines, \"quoted\"\r\n-end",
            date: Date(timeIntervalSince1970: 1_772_600_000), category: "'+x", discretionaryValue: 6
        )
        let text = ExpenseCSV.text(for: [original])
        #expect(text.contains("\"'=SUM(A1)\"") && text.contains(",0.30,"))
        let locale = Locale(identifier: region)
        let file = try ExpenseCSV.read(
            text, locale: locale, calendar: calendar(region == "th_TH" ? .buddhist : .gregorian, locale)
        )
        let expense = try #require(file.expenses.first)
        #expect(file.failures.isEmpty && file.assumedDate == nil && file.idsFromFile == [original.id])
        #expect(expense.id == original.id && expense.name == original.name && expense.note == original.note)
        #expect(expense.category == original.category && expense.date == original.date && expense.amount == 0.3)
        #expect(expense.typeMap == DISCRETIONARY && expense.discretionaryValue == 6)
    }

    @Test("An old date that fits only one order is read in that order anywhere", arguments: ["en_US", "en_GB", "ja_JP"])
    func clearOldDates(region: String) throws {
        // 3/15 settles the order for 3/4 as well.
        let file = try ExpenseCSV.read(oldFile("3/4/26", "3/15/26"), locale: Locale(identifier: region))
        #expect(file.expenses.map(\.date) == [try date(2026, 3, 4), try date(2026, 3, 15)])
        #expect(file.assumedDate == nil)
    }

    @Test("Spaces around a category do not count, and only spaces are no category", arguments: [
        (" Food ", "Food"), ("\n", NO_CATEGORY), ("  ", NO_CATEGORY)
    ])
    func categorySpaces(text: String, category: String) throws {
        let row = "\"3/15/26\",\"Item\",Necessary,5.0,\"\",\"\(text)\",0.0"
        let file = try ExpenseCSV.read(Self.oldHeader + "\n" + row, locale: Locale(identifier: "en_US"))
        #expect(file.expenses.map(\.category) == [category])
    }

    @Test("Other regions' old dates", arguments: ["15.03.26", "15/03/2026", "2026/03/15"])
    func otherOldDates(text: String) throws {
        let file = try ExpenseCSV.read(oldFile(text), locale: Locale(identifier: "en_US"))
        #expect(file.expenses.map(\.date) == [try date(2026, 3, 15)])
    }

    @Test("An unclear old date is read as the region writes it, and reported")
    func unclearOldDate() throws {
        let american = try ExpenseCSV.read(oldFile("3/4/26"), locale: Locale(identifier: "en_US"))
        #expect(american.expenses.map(\.date) == [try date(2026, 3, 4)])
        #expect(american.assumedDate?.text == "3/4/26")
        let british = try ExpenseCSV.read(oldFile("3/4/26"), locale: Locale(identifier: "en_GB"))
        #expect(british.expenses.map(\.date) == [try date(2026, 4, 3)])
        #expect(try ExpenseCSV.read(oldFile("3/3/26"), locale: Locale(identifier: "en_US")).assumedDate == nil)
    }

    @Test("Old dates: no future year, and the Thai calendar")
    func oldYears() throws {
        let file = try ExpenseCSV.read(oldFile("6/1/49"), locale: Locale(identifier: "en_US"))
        #expect(file.expenses.map(\.date) == [try date(1949, 6, 1)])
        let thai = Locale(identifier: "th_TH")
        let thaiFile = try ExpenseCSV.read(oldFile("4/3/69"), locale: thai, calendar: calendar(.buddhist, thai))
        #expect(thaiFile.expenses.map(\.date) == [try date(2026, 3, 4)])
    }

    @Test("A bad value refuses its row and says why", arguments: [
        ("\"2/30/26\",Item,Necessary,5,,,", ExpenseCSV.RowProblem.csvDate),
        ("2026-03-04, ,Necessary,5,,,", .csvName),
        ("2026-03-04,Item,Other,5,,,", .csvType),
        ("2026-03-04,Item,Necessary,nan,,,", .csvAmount),
        ("2026-03-04,Item,Necessary,inf,,,", .csvAmount),
        ("2026-03-04,Item,Necessary,-5,,,", .csvAmount),
        ("2026-03-04,Item,Necessary,0x10,,,", .csvAmount),
        ("2026-03-04,Item,Necessary,\"12,50\",,,", .csvAmount),
        ("2026-03-04,Item,Necessary,1e99,,,", .csvAmount),
        ("2026-03-04,Item,Necessary,5,,,8", .csvPriority),
        ("2026-03-04,Item,Necessary,5,,,2.5", .csvPriority),
        ("2026-03-04,Item,Necessary,12", .csvFields),
        ("2026-03-04,Item,Necessary,1,,,,234.50", .csvFields),
        ("0026-03-04,Item,Necessary,5,,,", .csvDate),
        ("2206-03-04T10:00:00Z,Item,Necessary,5,,,", .csvDate),
        ("6/1/2569,Item,Necessary,5,,,", .csvDate)
    ])
    func badRow(row: String, problem: ExpenseCSV.RowProblem) throws {
        let file = try ExpenseCSV.read("\(Self.oldHeader)\n2026-03-04,Good,necessary,1e-05,,,\n\n\(row)\n")
        #expect(file.expenses.map(\.name) == ["Good"])
        #expect(file.failures.map(\.row) == [4] && file.failures.first?.problem == problem)
    }

    @Test("A file cut off anywhere never passes for a whole one")
    func cutOff() throws {
        let expense = ExpenseModel(name: "Rent", amount: 1234.56, note: "March", date: Date())
        let text = ExpenseCSV.text(for: [expense]).trimmingCharacters(in: .newlines)
        for length in (Self.oldHeader.count + 5)..<text.count {
            guard let file = try? ExpenseCSV.read(String(text.prefix(length))) else { continue }
            #expect(file.expenses.allSatisfy { $0.amount == 1234.56 && $0.note == "March" })
        }
    }

    @Test("What the app stored it takes back")
    func ownRows() throws {
        let expenses = [("  ", -5.0), ("", 2e9), ("\u{301}\u{200D}x", 0.125)].map {
            ExpenseModel(name: $0.0, amount: $0.1, note: "\u{FE0F}n")
        }
        let file = try ExpenseCSV.read(ExpenseCSV.text(for: expenses))
        #expect(file.failures.isEmpty)
        #expect(file.expenses.map(\.name) == expenses.map(\.name))
        #expect(file.expenses.map(\.amount) == [-5, 2e9, 0.13])
        #expect(file.expenses.allSatisfy { $0.note == "\u{FE0F}n" })
    }

    @Test("A quote inside plain text is only a quote")
    func plainQuotes() throws {
        let rows = ["6\" pipe", "Rent", "8\" pipe", "Food"].map { "2026-03-04,\($0),Necessary,5,,," }
        let file = try ExpenseCSV.read(([Self.oldHeader] + rows).joined(separator: "\n"))
        #expect(file.expenses.map(\.name) == ["6\" pipe", "Rent", "8\" pipe", "Food"])
    }

    @Test("Every region reads back the dates it wrote")
    func everyRegion() throws {
        let day = try date(2026, 3, 15)
        for identifier in Locale.availableIdentifiers {
            let locale = Locale(identifier: identifier)
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.dateStyle = .short
            formatter.timeStyle = .none
            let text = formatter.string(from: day)
            let file = try ExpenseCSV.read(oldFile(text), locale: locale, calendar: locale.calendar)
            #expect(file.expenses.map(\.date) == [day], "\(identifier): \(text)")
        }
    }

    @Test("A text without the column names or with an open quote is refused")
    func badFile() {
        #expect(throws: ExpenseCSV.FileProblem.csvNoColumns) { try ExpenseCSV.read("2026-03-04,Item,Necessary,5") }
        #expect(throws: ExpenseCSV.FileProblem.csvOpenQuote) { try ExpenseCSV.read("\(Self.oldHeader)\n2026-03-04,\"Item") }
    }

    @Test("The columns of version 1.2, in its order")
    func version1File() throws {
        let file = try ExpenseCSV.read("""
        \u{FEFF}id,name,type,amount,note,date
        "6F9619FF-8B86-4D01-B42D-00CF4FC964FF",Rent,Necessary,900.5,"March",3/15/24
        """, locale: Locale(identifier: "en_US"))
        let expense = try #require(file.expenses.first)
        #expect(expense.name == "Rent" && expense.amount == 900.5 && expense.note == "March")
        #expect(expense.date == (try date(2024, 3, 15)))
    }

    @Test("Every problem has its message")
    func messages() {
        for key in ExpenseCSV.FileProblem.allCases.map(\.rawValue) + ExpenseCSV.RowProblem.allCases.map(\.rawValue) {
            #expect(Message.text(forKey: key) != key)
        }
    }

    @Test("Files saved as UTF-8 or UTF-16 can be read, others not")
    func encodings() throws {
        #expect(DataManagementView.text(from: Data("Café".utf8)) == "Café")
        #expect(DataManagementView.text(from: try #require("Café".data(using: .utf16))) == "Café")
        #expect(DataManagementView.text(from: Data([0x43, 0xE9, 0x20])) == nil)
    }
}

@Suite("Merging a CSV file")
struct CSVMergeTests {
    private func store(_ expenses: [ExpenseModel]) throws -> ModelContext {
        let configuration = ModelConfiguration(
            schema: DataStore.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
        )
        let context = ModelContext(try ModelContainer(for: DataStore.schema, configurations: [configuration]))
        expenses.forEach { context.insert($0) }
        try context.save()
        return context
    }

    private func merge(_ text: String, into context: ModelContext) throws -> (inserted: Int, skipped: Int) {
        try DataStore.importExpenses(try ExpenseCSV.read(text), replacing: false, in: context)
    }

    @Test("A second equal purchase is added, and merging again adds nothing")
    func equalPurchases() throws {
        let date = Date()
        let coffees = (1...2).map { _ in ExpenseModel(name: "Coffee", amount: 4.5, date: date) }
        let text = ExpenseCSV.text(for: coffees)
        // Only the second is stored, so the first is the one that is missing.
        let context = try store([coffees[1]])
        #expect(try merge(text, into: context) == (1, 1))
        #expect(try merge(text, into: context) == (0, 2))
        let ids = try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.id)
        #expect(Set(ids) == Set(coffees.map(\.id)))
    }

    @Test("Old expenses that share one id are told apart by their details")
    func sharedID() throws {
        let expenses = ["Rent", "Coffee", "Shoes"].map { ExpenseModel(name: $0, amount: 5) }
        for expense in expenses { expense.id = expenses[0].id }
        let text = ExpenseCSV.text(for: expenses)
        let coffeeOnly = ExpenseCSV.text(for: [expenses[1]])
        let context = try store(expenses)
        #expect(try merge(text, into: context) == (0, 3))
        #expect(try merge(coffeeOnly, into: context) == (0, 1))
        context.delete(expenses[2])
        try context.save()
        #expect(try merge(text, into: context) == (1, 2))
        #expect(try context.fetch(FetchDescriptor<ExpenseModel>()).map(\.name).sorted() == ["Coffee", "Rent", "Shoes"])
    }

    @Test("An export from the first phone does not double what an old file brought")
    func afterOldFile() throws {
        let noon = try #require(Calendar.current.date(bySettingHour: 12, minute: 5, second: 0, of: Date()))
        let expenses = [ExpenseModel(name: "Rent", amount: 900, date: noon), ExpenseModel(name: "Tea", amount: 3, date: noon)]
        let context = try store(expenses.map {
            ExpenseModel(name: $0.name, amount: $0.amount, date: Calendar.current.startOfDay(for: noon))
        })
        let copies = try context.fetch(FetchDescriptor<ExpenseModel>())
        #expect(try merge(ExpenseCSV.text(for: expenses), into: context) == (0, 2))
        // And back the other way.
        let firstPhone = try store(expenses)
        #expect(try merge(ExpenseCSV.text(for: copies), into: firstPhone) == (0, 2))
    }

    @Test("Japanese era years")
    func japaneseEra() throws {
        let locale = Locale(identifier: "ja_JP@calendar=japanese")
        let file = try ExpenseCSV.read(
            "date,name,expenseType,amount\nR8/03/08,Tea,Necessary,3", locale: locale, calendar: locale.calendar
        )
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 8))
        #expect(file.expenses.map(\.date) == [day] && file.assumedDate == nil)
    }

    @Test("Equal purchases with and without a time pair up in any order", arguments: [false, true])
    func mixedTimes(isReversed: Bool) throws {
        let midnight = Calendar.current.startOfDay(for: Date())
        func pair() -> [ExpenseModel] {
            [midnight, midnight + 43_200].map { ExpenseModel(name: "Tea", amount: 3, date: $0) }
        }
        let file = isReversed ? pair().reversed() : pair()
        #expect(try merge(ExpenseCSV.text(for: file), into: try store(pair())) == (0, 2))
    }

    @Test("A long history merges quickly", .timeLimit(.minutes(1)))
    func longHistory() throws {
        let expenses = (0..<5000).map { ExpenseModel(name: "Item \($0)", amount: Double($0), note: "n") }
        let text = ExpenseCSV.text(for: expenses)
        #expect(try merge(text, into: try store(expenses)) == (0, 5000))
    }
}
