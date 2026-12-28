//
//  LanguageTests.swift
//  iSpendTests
//

import Foundation
import Testing
@testable import iSpend

private let translations = ["fr", "es"]
private let catalogs = ["Localizable", "Messages"]

/// A string catalog as it is in the repo. The unit tests carry a copy. Xcode
/// adds each new text to it, still without translations, when it builds.
private struct Catalog: Decodable {
    struct Entry: Decodable {
        let shouldTranslate: Bool?
        let localizations: [String: Localization]?
    }

    struct Localization: Decodable {
        let stringUnit: Unit?
        let variations: Variations?

        /// The text, or each of its forms where it depends on a count.
        var texts: [String] {
            (stringUnit.map { [$0] } ?? variations?.plural.values.compactMap(\.stringUnit) ?? [])
                .filter { $0.state == "translated" }.map(\.value)
        }
    }

    struct Variations: Decodable {
        let plural: [String: Localization]
    }

    struct Unit: Decodable {
        let state: String
        let value: String
    }

    let strings: [String: Entry]

    static func named(_ name: String) throws -> Catalog {
        let bundle = Bundle(for: BundleMarker.self)
        let url = try #require(bundle.url(forResource: name, withExtension: "xcstrings"))
        return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
    }
}

private final class BundleMarker {}

@Suite("French and Spanish")
struct LanguageTests {
    @Test("Every text is translated and fills in the same values", arguments: translations, catalogs)
    func everyTextIsTranslated(language: String, name: String) throws {
        let entries = try Catalog.named(name).strings.filter { $0.value.shouldTranslate != false }
        #expect(!entries.isEmpty)
        for (key, entry) in entries {
            let translated = entry.localizations?[language]?.texts ?? []
            #expect(!translated.isEmpty && translated.allSatisfy { !$0.isEmpty }, "\(language): \(key)")
            let english = entry.localizations?["en"]?.texts.first ?? key
            for text in translated {
                #expect(placeholders(in: text) == placeholders(in: english), "\(language): \(key)")
            }
        }
    }

    @Test("Counts use the right form of the word", arguments: [
        ("en", 1, "1 expense"), ("en", 2, "2 expenses"), ("en", 0, "0 expenses"),
        ("fr", 1, "1 dépense"), ("fr", 2, "2 dépenses"), ("fr", 0, "0 dépense"),
        ("es", 1, "1 gasto"), ("es", 2, "2 gastos"), ("es", 0, "0 gastos")
    ])
    func plurals(language: String, count: Int, expected: String) throws {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let format = try #require(Bundle(path: path)).localizedString(forKey: "%lld expenses", value: nil, table: nil)
        #expect(String(format: format, locale: Locale(identifier: language), count) == expected)
    }

    @Test("Having no category is stored the same in every language, and is not a category")
    func noCategory() {
        #expect(NO_CATEGORY == "None")
        #expect(ExpenseModel(category: "Food").categoryLabel == "Food")
        #expect(ExpenseCSV.text(for: [ExpenseModel(name: "Tea", amount: 2)]).contains("\"None\""))
        #expect(ExpenseModel.isNoCategory("none") && !ExpenseModel.isNoCategory("Food"))
        #expect(ExpenseModel.isNoCategory(ExpenseModel().categoryLabel))
    }

    @Test("An imported category that means having none becomes none", arguments: ["", "None", "none"])
    func importedNoCategory(category: String) throws {
        let file = try ExpenseCSV.read("date,name,expenseType,amount,category\n2026-03-04,Tea,Necessary,5,\(category)")
        #expect(file.expenses.map(\.category) == [NO_CATEGORY])
    }

    private func placeholders(in text: String) -> [String] {
        text.matches(of: /%(?:lld|@)/).map { String($0.output) }
    }
}

@Suite("An amount typed in the name")
struct AmountInNameTests {
    @Test("Is read as the region writes it", arguments: [
        ("Lunch 12.50", "en_US", "Lunch", 12.5),
        ("TV 1,250.99", "en_US", "TV", 1250.99),
        ("Lunch $12.50", "en_US", "Lunch", 12.5),
        ("Déjeuner 12,50", "fr_FR", "Déjeuner", 12.5),
        ("Déjeuner 12.50 $", "fr_FR", "Déjeuner", 12.5),
        ("Déjeuner 12,50\u{a0}$US", "fr_FR", "Déjeuner", 12.5),
        ("Lunch 12 $ US", "fr_CA", "Lunch", 12),
        ("5$ 2 cafés", "fr_CA", "2 cafés", 5),
        ("☕️ 4.50", "en_US", "☕️", 4.5),
        ("Lunch, 12.50", "en_US", "Lunch,", 12.5),
        ("3.5mm cable 12.50", "en_US", "3.5mm cable", 12.5),
        ("Déjeuner 12,50 $US", "fr_FR", "Déjeuner", 12.5),
        ("Café 4,50", "es_ES", "Café", 4.5),
        ("Tele 1.250,99", "es_ES", "Tele", 1250.99),
        ("Café 4.50", "es_MX", "Café", 4.5),
        ("5$ café", "es_ES", "café", 5),
        ("5$ de café", "fr_FR", "de café", 5),
        ("iPhone X $999", "en_US", "iPhone X", 999),
        ("iPhone X 999.00", "en_US", "iPhone X", 999),
        ("4x4 rental $80", "en_US", "4x4 rental", 80),
        ("2XL shirt $20", "en_US", "2XL shirt", 20),
        ("Xbox 360 $200", "en_US", "Xbox 360", 200),
        ("x-ray $50", "en_US", "x-ray", 50),
        ("Lunch $12 @ Starbucks", "en_US", "Lunch @ Starbucks", 12),
        ("Lunch: $12.50", "en_US", "Lunch:", 12.5),
        ("12.50 USD lunch", "en_US", "lunch", 12.5),
        ("12.50 USDA steak", "en_US", "USDA steak", 12.5),
        ("7up 2.00", "en_US", "7up", 2),
        ("2 for 1 pizza 12.50", "en_US", "2 for 1 pizza", 12.5),
        ("iPhone 15 12.50", "en_US", "iPhone 15", 12.5),
        ("iPhone 15 $999", "en_US", "iPhone 15", 999),
        ("Lunch $12 with Bob", "en_US", "Lunch with Bob", 12),
        ("$ 12 USD lunch", "en_US", "lunch", 12)
    ])
    func isRead(text: String, region: String, name: String, amount: Double) {
        let result = separateNumbersAndLetters(from: text, locale: Locale(identifier: region))
        #expect(result.letters == name)
        #expect(result.number == amount)
    }

    @Test("Stays in the name when it could be read wrongly", arguments: [
        ("Café 4.50", "es_ES"), ("Télé 1 250", "fr_FR"), ("Lunch 12,50", "en_US"), ("Tele 1 250,99", "es_ES"),
        ("TV 1'250", "de_CH"), ("TV 1 250", "en_US"), ("Trip 12.5.26", "en_US"),
        ("iPhone 15 999 $US", "fr_FR"), ("TV $1 250", "en_US"), ("Télé 1 250,99", "fr_FR"),
        ("12,50 € déjeuner", "fr_FR"), ("12 $ CA lunch", "fr_CA"), ("12 $ 2 cafés", "fr_FR"),
        ("Menu 5 $ 10 $", "fr_FR"), ("Lunch 12 50 $", "fr_FR"), ("Noël 25.12", "fr_FR"), ("Dîner 19.30", "fr_FR"),
        ("Dîner 45,00, pourboire 9,00", "fr_FR"), ("12,50 euros déjeuner", "fr_FR"), ("2x 3,50", "fr_FR")
    ])
    func isLeft(text: String, region: String) {
        let result = separateNumbersAndLetters(from: text, locale: Locale(identifier: region))
        #expect(result.letters == text)
        #expect(result.number == nil)
    }

    @Test("Is not a number that is part of the name", arguments: [
        "iPhone 15", "7up", "Coffee 5", "WD-40", "2 for 1 pizza", "Beef 12 USDA prime", "Cable 2.50 m",
        "Cable 2.50m", "Firefox v3.50", "Lunch €12.50", "Lunch 12.50 €", "Lunch A$12.50", "Refund -12.50",
        "Refund -$5", "Pens $5-10", "Free $0.00", "Lunch 12.50 tip 2.00", "TV 1,250", "42",
        "12.50 € lunch", "Lunch € 12.50", "Lunch EUR 12.50", "Lunch CA$ 12.50", "Lunch $12 CAD", "Lunch US$ 12",
        "Lunch €12.50 tip 2.00", "Refund - $5", "Refund - 12.50", "Pens $5 - 10", "12.50 % tax", "Coffee 2 x 3.50",
        "iPhone 15 $ 999", "$",
        "Dinner 45.00, tip 9.00", "12.50 lunch (2.00 tip)", "Coffee 2x $3.50", "Coffee $3.50 x2", "Coffee 2 @ 3.50",
        "Coffee 2 X 3.50", "Coffee 2X 3.50", "Coffee $3.50 X2", "Coffee $3.50 X 2", "Coffee $3.50 (x2)",
        "Coffee (2x) 3.50", "2 coffees $3.50 each", "2 coffees ($3.50 each)", "2 coffees $3.50 Each.",
        "2xCoffee $3.50", "Coffee $3.50 (×2)", "Coffee ×2 3.50", "2 × coffee 3.50", "Coffee $3.50 @ 2",
        "Coffee $3.50 @2", "2 cafés $3.50 c/u", "2 cafés $3.50 chacun",
        "Lunch eur 12.50"
    ])
    func isPartOfTheName(text: String) {
        let result = separateNumbersAndLetters(from: text, locale: Locale(identifier: "en_US"))
        #expect(result.letters == text)
        #expect(result.number == nil)
    }
}
