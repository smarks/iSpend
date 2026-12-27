//
//  ExpenseModel.swift
//  iSpend
//
//  Created by Spencer Marks on 8/13/24.
//

import Foundation
import SwiftData

enum ExpenseType: String, Codable, Equatable, CaseIterable {
    case necessary = "Necessary"
    case discretionary = "Discretionary"

    var intValue: Int {
        switch self {
        case .necessary: return 1
        case .discretionary: return 2
        }
    }

    init(from intValue: Int) {
        switch intValue {
        case 1: self = .necessary
        default: self = .discretionary
        }
    }
}

@Model
final class ExpenseModel {
    /// Not unique: expenses stored before this property was added all got the same
    /// value. Use `persistentModelID` to tell expenses apart.
    var id: UUID = UUID()
    var name: String = ""
    var typeMap: Int = NECESSARY
    var amount: Double = 0
    var note: String = ""
    var date: Date = Date()
    var category: String = NO_CATEGORY
    var discretionaryValue: Double = 0

    // Computed from typeMap — not persisted separately.
    var expenseType: ExpenseType {
        get { ExpenseType(from: typeMap) }
        set { typeMap = newValue.intValue }
    }

    /// The category as the screens show it.
    var categoryLabel: String { Self.label(forCategory: category) }

    static func label(forCategory category: String) -> String {
        category == NO_CATEGORY ? String(localized: "None") : category
    }

    /// Whether a typed category means having none, so it cannot be a real one.
    static func isNoCategory(_ text: String) -> Bool {
        [NO_CATEGORY, label(forCategory: NO_CATEGORY)].contains { $0.caseInsensitiveCompare(text) == .orderedSame }
    }

    init(name: String = "",
         type: Int = NECESSARY,
         amount: Double = 0,
         note: String = "",
         date: Date = Date(),
         category: String = NO_CATEGORY,
         discretionaryValue: Double = 0) {

        self.id = UUID()
        self.name = name
        self.typeMap = type
        self.amount = amount
        self.note = note
        self.date = date
        self.category = category
        self.discretionaryValue = discretionaryValue
    }

    /// What makes two expenses the same purchase: name, amount and day.
    struct Purchase: Hashable {
        let name: String
        /// In cents, so that a stored fraction of one does not count.
        let cents: Double
        let day: Date
    }

    /// Everything there is to see about an expense.
    struct Details: Hashable {
        let purchase: Purchase
        let note: String
        let category: String
        let type: Int
        let priority: Double
    }

    var purchase: Purchase {
        Purchase(name: name, cents: (amount * 100).rounded(), day: Calendar.current.startOfDay(for: date))
    }

    var details: Details {
        Details(purchase: purchase, note: note, category: category, type: typeMap, priority: discretionaryValue)
    }

    func isSamePurchase(as other: ExpenseModel) -> Bool {
        purchase == other.purchase
    }
}
