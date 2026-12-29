//
//  ExpenseDraft.swift
//  iSpend
//

import Foundation

/// The expense being edited, kept apart from the stored one until Done.
struct ExpenseDraft: Equatable {
    var name: String
    var amount: MoneyEntry
    var note: String
    var date: Date
    var category: String
    private(set) var type: Int
    private(set) var priority: Int
    /// Whether the priority was stored or picked, not just filled in here.
    private(set) var isPriorityChosen: Bool

    /// Levels 1 to 3 are necessary and 4 to 7 discretionary.
    static let priorities = 1...7
    static let indulgent = 6
    static let dontDoIt = 7

    /// What a priority is called.
    static func label(forPriority level: Int) -> LocalizedStringResource {
        switch level {
        case 1: return "Essential"
        case 2: return "Important"
        case 3: return "Necessary"
        case 4: return "Could Skip"
        case 5: return "Discretionary"
        case indulgent: return "Indulgent"
        case dontDoIt: return "Don't Do It"
        default: return "–"
        }
    }

    init(_ expense: ExpenseModel) {
        name = expense.name
        amount = MoneyEntry(amount: expense.amount, rule: .moreThanZero)
        note = expense.note
        date = expense.date
        category = expense.category
        type = expense.typeMap
        // New expenses, and some old ones, have no priority yet: start in the
        // middle of their group.
        let stored = Int(exactly: expense.discretionaryValue.rounded()) ?? 0
        isPriorityChosen = Self.priorities.contains(stored)
        priority = isPriorityChosen ? stored : (expense.typeMap == DISCRETIONARY ? 5 : 2)
    }

    var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && amount.amount != nil
    }

    /// Sets the priority, and with it the group the expense belongs to.
    mutating func setPriority(_ level: Int) {
        priority = level
        isPriorityChosen = true
        type = level > 3 ? DISCRETIONARY : NECESSARY
    }

    /// The question to ask before saving, when a priority that calls for one was
    /// picked since `original`. One the expense already had is not asked about again.
    func questionBeforeSaving(original: ExpenseDraft) -> LocalizedStringResource? {
        guard priority != original.priority else { return nil }
        switch priority {
        case Self.indulgent: return "Are you sure?"
        case Self.dontDoIt: return "Are you really sure?"
        default: return nil
        }
    }

    /// Moves an amount typed in the name, as in "Lunch 12.50", to its field.
    mutating func takeAmountFromName() {
        guard amount.isEmpty else { return }
        let parts = separateNumbersAndLetters(from: name)
        amount.text = MoneyEntry.editingText(for: parts.number ?? 0, locale: .current)
        name = parts.letters
    }

    /// Writes the fields that differ from `original`, so a change that synced
    /// in while the editor was open is not undone. A new expense has no
    /// original and takes every field.
    func apply(to expense: ExpenseModel, original: ExpenseDraft? = nil) {
        guard let amount = amount.amount else { return }
        if name != original?.name { expense.name = name }
        if self.amount != original?.amount { expense.amount = amount }
        if note != original?.note { expense.note = note }
        if date != original?.date { expense.date = date }
        if category != original?.category { expense.category = category }
        if priority != original?.priority || type != original?.type
            || isPriorityChosen != original?.isPriorityChosen {
            expense.typeMap = type
            expense.discretionaryValue = Double(priority)
        }
    }
}
