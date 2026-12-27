//
//  MoneyEntryTests.swift
//  iSpendTests
//

import Foundation
import Testing
@testable import iSpend

private let unitedStates = Locale(identifier: "en_US")
private let france = Locale(identifier: "fr_FR")
private let germany = Locale(identifier: "de_DE")

private func entry(
    _ text: String,
    storedAmount: Double = 0,
    rule: MoneyEntry.Rule = .moreThanZero,
    locale: Locale = unitedStates
) -> MoneyEntry {
    var entry = MoneyEntry(amount: storedAmount, rule: rule, locale: locale)
    entry.text = text
    return entry
}

@Suite("Money entry")
struct MoneyEntryTests {
    @Test("Reads amounts as each region writes them", arguments: [
        ("12.50", "en_US", 12.5), ("500", "en_US", 500), (".5", "en_US", 0.5), ("12.", "en_US", 12),
        ("0.01", "en_US", 0.01), ("1,234.50", "en_US", 1234.5), ("$12.50", "en_US", 12.5), (" 7 ", "en_US", 7),
        ("US$12.50", "en_CA", 12.5), ("USD 12.50", "en_AU", 12.5), ("12,50 $US", "fr_FR", 12.5),
        ("999,999,999.99", "en_US", 999_999_999.99),
        ("750,50", "fr_FR", 750.5), ("750.50", "fr_FR", 750.5), ("1 234,50", "fr_FR", 1234.5),
        ("1\u{202F}234,50", "fr_FR", 1234.5),
        ("750,50", "de_DE", 750.5), ("1.234,50", "de_DE", 1234.5), ("1.234", "de_DE", 1234),
        ("1'234.50", "de_CH", 1234.5), ("12,34,567", "en_IN", 1_234_567),
        ("١٢٫٥٠", "ar_EG", 12.5)
    ])
    func readsAmount(text: String, region: String, expected: Double) {
        #expect(entry(text, locale: Locale(identifier: region)).amount == expected)
    }

    @Test("Refuses what it cannot read, and says why", arguments: [
        ("", "en_US", MoneyProblem.missing), ("   ", "en_US", .missing),
        ("0", "en_US", .zero), ("0.00", "en_US", .zero),
        ("abc", "en_US", .notANumber), ("inf", "en_US", .notANumber), ("nan", "en_US", .notANumber),
        ("1e5", "en_US", .notANumber), (".", "en_US", .notANumber), ("$", "en_US", .notANumber),
        ("0.0012.50", "en_US", .notANumber), ("12,50", "en_US", .notANumber), ("½", "en_US", .notANumber),
        ("1,,234", "en_US", .notANumber), (",123", "en_US", .notANumber),
        ("750.50", "de_DE", .notANumber),
        ("12$50", "en_US", .notANumber), ("1$2", "en_US", .notANumber), ("1-2", "en_US", .notANumber),
        ("1,23,456", "en_US", .notANumber),
        ("-5", "en_US", .negative), ("-$5", "en_US", .negative), ("$-5", "en_US", .negative), ("0.0012", "en_US", .tooManyDecimals), ("12.505", "en_US", .tooManyDecimals),
        ("1000000000", "en_US", .tooLarge), (String(repeating: "9", count: 400), "en_US", .tooLarge)
    ])
    func refuses(text: String, region: String, expected: MoneyProblem) {
        let refused = entry(text, locale: Locale(identifier: region))
        #expect(refused.problem == expected)
        #expect(refused.amount == nil)
    }

    @Test("A budget can be empty or zero, but not unreadable")
    func budgetRule() {
        #expect(entry("", storedAmount: 400, rule: .zeroAllowed).amount == 0)
        #expect(entry("0", rule: .zeroAllowed).amount == 0)
        #expect(entry("inf", rule: .zeroAllowed).problem == .notANumber)
        #expect(entry("-1", rule: .zeroAllowed).problem == .negative)
    }

    @Test("Starts empty for zero, so typing never lands beside other digits")
    func startsEmpty() {
        #expect(MoneyEntry(amount: 0, rule: .moreThanZero, locale: unitedStates).text.isEmpty)
        // What the old field saved for 12.50. It shows as $0.00, so ask again.
        let damaged = MoneyEntry(amount: 0.0012, rule: .moreThanZero, locale: unitedStates)
        #expect(damaged.text.isEmpty)
        #expect(damaged.problem == .missing)
    }

    @Test("Starts with the stored amount as the region writes it, and reads it back", arguments: [
        ("en_US", "1234.50"), ("fr_FR", "1234,50"), ("de_DE", "1234,50"), ("de_CH", "1234.50"), ("ar_EG", "١٢٣٤٫٥٠")
    ])
    func startingText(region: String, expected: String) {
        let locale = Locale(identifier: region)
        let stored = MoneyEntry(amount: 1234.5, rule: .moreThanZero, locale: locale)
        #expect(stored.text == expected)
        #expect(entry(expected, locale: locale).amount == 1234.5)
    }

    @Test("An amount that is not edited keeps its stored value")
    func keepsStoredValue() {
        var stored = MoneyEntry(amount: 12.345, rule: .moreThanZero, locale: unitedStates)
        #expect(stored.amount == 12.345)
        stored.text = "12.30"
        #expect(stored.amount == 12.3)
        // Too large to type, but an import can hold it and its note must stay editable.
        #expect(MoneyEntry(amount: 2_000_000_000, rule: .moreThanZero, locale: unitedStates).amount == 2_000_000_000)
    }

    @Test("Every problem has a message")
    func messages() {
        for problem in MoneyProblem.allCases {
            #expect(Message.text(forKey: problem.rawValue, ["", ""]) != problem.rawValue)
        }
        for message in Message.allCases {
            // Without arguments: only that the message is in the catalog.
            let text = Bundle.main.localizedString(forKey: message.rawValue, value: nil, table: "Messages")
            #expect(text != message.rawValue)
        }
    }

    @Test("Amounts are shown in US dollars")
    func usDollars() {
        #expect(12.5.formatted(.localCurrency.locale(unitedStates)) == "$12.50")
        #expect(12.5.formatted(.localCurrency.locale(france)).contains("$"))
        #expect(12.5.formatted(.localCurrency.locale(germany)).contains("$"))
    }
}
