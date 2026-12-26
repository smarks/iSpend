//
//  BudgetDraft.swift
//  iSpend
//

import Foundation

/// A budget being edited, kept apart from the stored one until Save.
struct BudgetDraft: Equatable {
    var amount: MoneyEntry
    var period: BudgetPeriod
    /// The length of a custom period, as typed.
    var daysText: String

    static let dayLimits = 1...9999

    init(_ budget: BudgetModel) {
        amount = MoneyEntry(amount: budget.amount, rule: .zeroAllowed)
        period = budget.budgetPeriod
        daysText = String(budget.customPeriodDays)
    }

    /// The days to save, or nil while the text is not a length a period can have.
    var days: Int? {
        guard let digits = MoneyEntry.digits(in: daysText.trimmingCharacters(in: .whitespaces)),
              let days = Int(digits), Self.dayLimits.contains(days) else {
            return nil
        }
        return days
    }

    var areDaysValid: Bool {
        period != .custom || days != nil
    }

    var canSave: Bool {
        amount.amount != nil && areDaysValid
    }

    /// Writes the fields that differ from `original`, so a change that synced
    /// in while the screen was open is not undone, and the main screen, which
    /// edits only the amount, does not depend on the rest.
    func apply(to budget: BudgetModel, original: BudgetDraft) {
        if self.amount != original.amount, let amount = amount.amount { budget.amount = amount }
        if period != original.period { budget.budgetPeriod = period }
        if period == .custom, daysText != original.daysText, let days { budget.customPeriodDays = days }
    }
}
