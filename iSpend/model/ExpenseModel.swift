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
    var category: String = "None"
    var discretionaryValue: Double = 0

    // Computed from typeMap — not persisted separately.
    var expenseType: ExpenseType {
        get { ExpenseType(from: typeMap) }
        set { typeMap = newValue.intValue }
    }

    init(name: String = "",
         type: Int = NECESSARY,
         amount: Double = 0,
         note: String = "",
         date: Date = Date(),
         category: String = "None",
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

    /// Whether this is the same record, or the same purchase with the same details.
    func isCopy(of other: ExpenseModel) -> Bool {
        id == other.id || (
            isSamePurchase(as: other) && note == other.note && category == other.category
                && typeMap == other.typeMap && discretionaryValue == other.discretionaryValue
        )
    }

    /// Whether this is the same purchase: name, amount and day all match.
    func isSamePurchase(as other: ExpenseModel) -> Bool {
        name == other.name && amount == other.amount && Calendar.current.isDate(date, inSameDayAs: other.date)
    }
}
