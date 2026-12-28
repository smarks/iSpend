//
//  BudgetView.swift
//  iSpend
//
//  Created by Spencer Marks on 8/27/24.
//

import Foundation
import SwiftData
import SwiftUI

struct BudgetsView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var saveProblem: String?

    private let necessaryBudget: BudgetModel
    private let discretionaryBudget: BudgetModel
    @State private var necessary: BudgetDraft
    @State private var discretionary: BudgetDraft
    @State private var originalNecessary: BudgetDraft
    @State private var originalDiscretionary: BudgetDraft

    init(necessaryBudget: BudgetModel, discretionaryBudget: BudgetModel) {
        self.necessaryBudget = necessaryBudget
        self.discretionaryBudget = discretionaryBudget
        let necessary = BudgetDraft(necessaryBudget)
        let discretionary = BudgetDraft(discretionaryBudget)
        _necessary = State(initialValue: necessary)
        _discretionary = State(initialValue: discretionary)
        _originalNecessary = State(initialValue: necessary)
        _originalDiscretionary = State(initialValue: discretionary)
    }

    private var hasChanges: Bool {
        necessary != originalNecessary || discretionary != originalDiscretionary
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Necessary Budget") { BudgetFields(draft: $necessary) }
                Section("Discretionary Budget") { BudgetFields(draft: $discretionary) }
            }
            .navigationTitle("Set Budgets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    CancelEditingButton(hasChanges: hasChanges) { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save", action: save)
                    .disabled(!necessary.canSave || !discretionary.canSave)
                }
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .alert(problem: $saveProblem)
    }

    /// Closes the screen only once the budgets are stored.
    private func save() {
        do {
            try DataStore.allOrNothing(in: modelContext) {
                necessary.apply(to: necessaryBudget, original: originalNecessary)
                discretionary.apply(to: discretionaryBudget, original: originalDiscretionary)
            }
            dismiss()
        } catch {
            saveProblem = Message.budgetSaveFailed.text(error.localizedDescription)
        }
    }
}

/// The fields for one budget.
private struct BudgetFields: View {
    @Binding var draft: BudgetDraft

    var body: some View {
        MoneyField(label: "Amount", entry: $draft.amount)
        Picker("Period", selection: $draft.period) {
            ForEach(BudgetPeriod.allCases, id: \.self) { period in
                Text(period.label).tag(period)
            }
        }
        if draft.period == .custom {
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("Days in Period") {
                    TextField("Days", text: $draft.daysText)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                        .accessibilityLabel("Days in Period")
                }
                if !draft.areDaysValid {
                    ProblemText(text: Message.daysOutOfRange.text(
                        BudgetDraft.dayLimits.lowerBound, BudgetDraft.dayLimits.upperBound
                    ))
                }
            }
        }
    }
}

/// Changes one budget's amount from the main screen.
struct BudgetAmountEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var saveProblem: String?

    private let budget: BudgetModel
    @State private var draft: BudgetDraft
    @State private var original: BudgetDraft
    @FocusState private var isAmountFocused: Bool

    init(budget: BudgetModel) {
        self.budget = budget
        let draft = BudgetDraft(budget)
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                MoneyField(label: "Amount", entry: $draft.amount)
                    .focused($isAmountFocused)
            }
            .navigationTitle("Edit Budget")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { isAmountFocused = true }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelEditingButton(hasChanges: draft != original) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                    .disabled(draft.amount.amount == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(draft != original)
        .alert(problem: $saveProblem)
    }

    /// Closes the screen only once the budget is stored.
    private func save() {
        do {
            try DataStore.allOrNothing(in: modelContext) { draft.apply(to: budget, original: original) }
            dismiss()
        } catch {
            saveProblem = Message.budgetSaveFailed.text(error.localizedDescription)
        }
    }
}
