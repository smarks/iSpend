//
//  ExpenseCSV.swift
//  iSpend
//

import Foundation

/// Expenses as a CSV file that reads the same in every region.
enum ExpenseCSV {
    /// Columns are found by name, so their order in a file does not matter.
    enum Column: String, CaseIterable {
        case date, name, expenseType, amount, note, category, discretionaryValue, id

        /// Version 1.2 called the type column "type".
        var names: [String] {
            self == .expenseType ? ["expensetype", "type"] : [rawValue.lowercased()]
        }

        static let required: [Column] = [.date, .name, .expenseType, .amount]
    }

    /// Why nothing in a text can be imported. Each case names its message.
    enum FileProblem: String, Error, CaseIterable {
        case csvNoColumns
        case csvOpenQuote
    }

    /// Why a row cannot be imported. Each case names its message.
    enum RowProblem: String, Error, CaseIterable {
        case csvFields
        case csvDate
        case csvName
        case csvType
        case csvAmount
        case csvPriority
        case csvID
    }

    struct Import {
        struct Failure {
            /// Counted as a spreadsheet does, with the column names in row 1.
            let row: Int
            let problem: RowProblem
        }

        /// A date that could be read in more than one order, and how it was read.
        struct AssumedDate {
            let text: String
            let date: Date
        }

        var expenses: [ExpenseModel] = []
        /// The ids that came from the file. The others are new.
        var idsFromFile: Set<UUID> = []
        var failures: [Failure] = []
        var assumedDate: AssumedDate?
    }

    // MARK: - Writing

    static func text(for expenses: [ExpenseModel]) -> String {
        let header = Column.allCases.map(\.rawValue).joined(separator: ",")
        let rows = expenses.map { expense in
            Column.allCases.map { field($0, of: expense) }.joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\n") + "\n"
    }

    private static func field(_ column: Column, of expense: ExpenseModel) -> String {
        switch column {
        case .date: return expense.date.formatted(Date.ISO8601FormatStyle(timeZone: .current))
        case .name: return quoted(expense.name)
        case .expenseType: return expense.expenseType.rawValue
        case .amount: return String(format: "%.\(MoneyEntry.fractionDigits)f", inCents(expense.amount))
        case .note: return quoted(expense.note)
        case .category: return quoted(expense.category)
        case .discretionaryValue: return "\(expense.discretionaryValue)"
        case .id: return expense.id.uuidString
        }
    }

    private static func quoted(_ text: String) -> String {
        // An apostrophe keeps a spreadsheet from running the text as a formula.
        let safe = isFormula(text) ? "'" + text : text
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Whether `text` starts like a formula, with or without apostrophes before it.
    private static func isFormula(_ text: String) -> Bool {
        guard let first = text.drop(while: { $0 == "'" }).unicodeScalars.first else { return false }
        return "=+-@\t\r".unicodeScalars.contains(first)
    }

    // MARK: - Reading

    static func read(_ text: String, locale: Locale = .current, calendar: Calendar = .current) throws -> Import {
        var rows = try split(text)
        guard !rows.isEmpty else { return Import() }
        let names = rows.removeFirst().map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        var positions: [Column: Int] = [:]
        for column in Column.allCases {
            positions[column] = names.firstIndex { column.names.contains($0) }
        }
        guard Column.required.allSatisfy({ positions[$0] != nil }) else { throw FileProblem.csvNoColumns }

        func value(_ column: Column, in row: [String]) -> String {
            guard let position = positions[column], position < row.count else { return "" }
            let text = row[position]
            guard [.name, .note, .category].contains(column) else {
                return text.trimmingCharacters(in: .whitespaces)
            }
            // Files without ids were written before the apostrophe was added.
            return positions[.id] != nil && text.hasPrefix("'") && isFormula(text) ? String(text.dropFirst()) : text
        }

        // Row 2 is the first under the column names. Empty lines are not rows
        // that failed, but they count.
        let numbered = rows.enumerated().map { (number: $0.offset + 2, fields: $0.element) }
            .filter { $0.fields != [""] }
        let dates = CSVDates(numbered.map { value(.date, in: $0.fields) }, locale: locale, calendar: calendar)
        let ids = numbered.map { UUID(uuidString: value(.id, in: $0.fields)) }
        let hasIDs = positions[.id] != nil
        let timesUsed = Dictionary(ids.compactMap { $0 }.map { ($0, 1) }, uniquingKeysWith: +)

        var result = Import(assumedDate: dates.assumed)
        for (row, id) in zip(numbered, ids) {
            do {
                // A file that was cut off must not pass for a whole one.
                guard row.fields.count >= names.count,
                      row.fields.dropFirst(names.count).allSatisfy(\.isEmpty) else { throw RowProblem.csvFields }
                guard !hasIDs || id != nil || value(.id, in: row.fields).isEmpty else { throw RowProblem.csvID }
                let expense = try expense(
                    from: { value($0, in: row.fields) }, dates: dates, isOurs: id != nil
                )
                // Old expenses can share one id, which then says nothing.
                if let id, timesUsed[id] == 1 {
                    expense.id = id
                    result.idsFromFile.insert(id)
                }
                result.expenses.append(expense)
            } catch let problem as RowProblem {
                result.failures.append(.init(row: row.number, problem: problem))
            }
        }
        return result
    }

    /// - Parameter isOurs: Whether the app wrote the row. What it once stored it
    ///   takes back, also where it would no longer let someone enter it.
    private static func expense(
        from value: (Column) -> String, dates: CSVDates, isOurs: Bool
    ) throws -> ExpenseModel {
        guard let date = dates.date(from: value(.date)), isOurs || dates.isPlausible(date) else { throw RowProblem.csvDate }
        let name = value(.name)
        guard isOurs || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RowProblem.csvName
        }
        guard let type = ExpenseType.allCases.first(where: {
            $0.rawValue.caseInsensitiveCompare(value(.expenseType)) == .orderedSame
        }) else { throw RowProblem.csvType }
        guard let amount = number(from: value(.amount)),
              isOurs || (0..<NSDecimalNumber(decimal: MoneyEntry.limit).doubleValue).contains(amount)
        else { throw RowProblem.csvAmount }
        guard let priority = value(.discretionaryValue).isEmpty ? 0 : number(from: value(.discretionaryValue)),
              isOurs || priority == 0 || ExpenseDraft.priorities.contains(where: { Double($0) == priority })
        else { throw RowProblem.csvPriority }
        let trimmed = value(.category).trimmingCharacters(in: .whitespacesAndNewlines)
        let category = isOurs ? value(.category) : trimmed
        let hasNoCategory = trimmed.isEmpty || ExpenseModel.isNoCategory(category)
        return ExpenseModel(
            name: name, type: type.intValue, amount: inCents(amount), note: value(.note), date: date,
            category: hasNoCategory ? NO_CATEGORY : category, discretionaryValue: priority
        )
    }

    /// Reads plain digits with a point, and the exponents that earlier versions
    /// could write.
    private static func number(from text: String) -> Double? {
        guard text.wholeMatch(of: /-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?/) != nil,
              let number = Double(text), (number * 100).isFinite else { return nil }
        return number
    }

    private static func inCents(_ amount: Double) -> Double {
        (amount * 100).rounded() / 100
    }

    /// Splits the text into rows of fields. Quotes are read across the whole
    /// text, so a note can hold commas and line breaks.
    ///
    /// A `Character` can join a quote with an accent after it, so this goes by
    /// Unicode scalar.
    private static func split(_ text: String) throws -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var isQuoted = false
        let scalars = text.unicodeScalars
        var characters = (scalars.first == "\u{FEFF}" ? scalars.dropFirst() : scalars[...]).makeIterator()
        var next = characters.next()

        while let character = next {
            next = characters.next()
            switch (character, isQuoted) {
            case ("\"", true):
                if next == "\"" {
                    field.append(character)
                    next = characters.next()
                } else {
                    isQuoted = false
                }
            case (_, true):
                field.append(character)
            case ("\"", false) where field.allSatisfy({ $0 == " " }):
                // Anywhere else it is part of the text, as in 6" pipe.
                field.removeAll()
                isQuoted = true
            case (",", false):
                row.append(String(field))
                field.removeAll()
            case ("\n", false), ("\r", false):
                if character == "\r", next == "\n" { next = characters.next() }
                rows.append(row + [String(field)])
                row = []
                field.removeAll()
            default:
                field.append(character)
            }
        }
        if isQuoted { throw FileProblem.csvOpenQuote }
        if !row.isEmpty || !field.isEmpty { rows.append(row + [String(field)]) }
        return rows
    }
}

/// Reads the dates of one file. Files are written with ISO 8601 dates. Earlier
/// versions used the short date style of the region, which does not say whether
/// 3/4/26 is in March or April, so the order that fits the most rows is used.
private struct CSVDates {
    private enum Order: CaseIterable {
        case monthDayYear, dayMonthYear, yearMonthDay

        /// The order in which a region writes a short date.
        static func usual(in formatter: DateFormatter) -> Order {
            let format = formatter.dateFormat ?? ""
            switch format.first(where: { "yMd".contains($0) }) {
            case "y": return .yearMonthDay
            case "d": return .dayMonthYear
            default: return .monthDayYear
            }
        }
    }

    private(set) var assumed: ExpenseCSV.Import.AssumedDate?

    private let isoFormatter = ISO8601DateFormatter()
    private var order: Order
    private let gregorian: Calendar
    /// The region's own calendar, which its old files used.
    private let calendar: Calendar
    /// For the few regions that write the month as a word.
    private let regionFormatter = DateFormatter()

    init(_ texts: [String], locale: Locale, calendar: Calendar) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        self.gregorian = gregorian
        self.calendar = calendar
        regionFormatter.locale = locale
        regionFormatter.calendar = calendar
        regionFormatter.timeZone = calendar.timeZone
        regionFormatter.dateStyle = .short
        regionFormatter.timeStyle = .none
        order = Order.usual(in: regionFormatter)

        let usual = order
        let shortTexts = texts.filter { certainDate(from: $0) == nil }
        let counts = Order.allCases.map { order in
            (order: order, count: shortTexts.filter { shortDate(from: $0, order: order) != nil }.count)
        }
        let most = counts.map(\.count).max() ?? 0
        let best = counts.filter { $0.count == most }.map(\.order)
        guard most > 0, let first = best.first else { return }
        let chosen = best.contains(usual) ? usual : first
        order = chosen
        for text in shortTexts where Set(best.compactMap { shortDate(from: text, order: $0) }).count > 1 {
            if let date = shortDate(from: text, order: chosen) {
                assumed = .init(text: text, date: date)
                break
            }
        }
    }

    func date(from text: String) -> Date? {
        certainDate(from: text) ?? shortDate(from: text, order: order) ?? regionDate(from: text)
    }

    /// The formatter also takes days that do not exist, so the date has to be
    /// written the same way again.
    private func regionDate(from text: String) -> Date? {
        guard let date = regionFormatter.date(from: text), isPlausible(date),
              regionFormatter.string(from: date) == text else { return nil }
        return date
    }

    /// A date that can be read in one way only.
    private func certainDate(from text: String) -> Date? {
        if let date = isoDate(from: text) { return date }
        // R8/3/4 has an era year, which looks like a day or a month.
        return calendar.identifier == .japanese ? regionDate(from: text) : nil
    }

    private func isoDate(from text: String) -> Date? {
        if let date = isoFormatter.date(from: text) { return date }
        guard let match = text.wholeMatch(of: /([0-9]{4})-([0-9]{2})-([0-9]{2})/),
              let year = Int(match.1), let month = Int(match.2), let day = Int(match.3) else { return nil }
        return date(year: year, month: month, day: day, in: gregorian)
    }

    private func shortDate(from text: String, order: Order) -> Date? {
        // Some regions add letters, such as the AH of 26/09/1447 AH.
        let parts = text.split { !$0.isWholeNumber }.map { MoneyEntry.digits(in: String($0)) ?? "" }
        guard parts.count == 3 else { return nil }
        let (yearText, monthText, dayText): (String, String, String)
        switch order {
        case .monthDayYear: (monthText, dayText, yearText) = (parts[0], parts[1], parts[2])
        case .dayMonthYear: (dayText, monthText, yearText) = (parts[0], parts[1], parts[2])
        case .yearMonthDay: (yearText, monthText, dayText) = (parts[0], parts[1], parts[2])
        }
        guard monthText.count <= 2, dayText.count <= 2, [2, 4].contains(yearText.count),
              let year = Int(yearText), let month = Int(monthText), let day = Int(dayText) else { return nil }
        guard yearText.count == 2 else {
            return [calendar, gregorian].lazy
                .compactMap { self.date(year: year, month: month, day: day, in: $0) }
                .first(where: isPlausible)
        }
        let century = calendar.component(.year, from: Date()) / 100 * 100
        return [century, century - 100].lazy
            .compactMap { self.date(year: $0 + year, month: month, day: day, in: calendar) }
            .first(where: isPlausible)
    }

    /// Whether an expense can have this date: 49 is 1949 and not 2049.
    func isPlausible(_ date: Date) -> Bool {
        let nextYear = gregorian.date(byAdding: .year, value: 1, to: Date()) ?? Date()
        return date <= nextYear && gregorian.component(.year, from: date) >= 1900
    }

    private func date(year: Int, month: Int, day: Int, in calendar: Calendar) -> Date? {
        let components = DateComponents(calendar: calendar, year: year, month: month, day: day)
        return components.isValidDate ? components.date : nil
    }
}
