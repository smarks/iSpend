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

    @Bindable var necessaryBudget: BudgetModel
    @Bindable var discretionaryBudget: BudgetModel

    @State private var necessaryEntry: MoneyEntry
    @State private var discretionaryEntry: MoneyEntry

    init(necessaryBudget: BudgetModel, discretionaryBudget: BudgetModel) {
        self.necessaryBudget = necessaryBudget
        self.discretionaryBudget = discretionaryBudget
        _necessaryEntry = State(initialValue: MoneyEntry(amount: necessaryBudget.amount, rule: .zeroAllowed))
        _discretionaryEntry = State(initialValue: MoneyEntry(amount: discretionaryBudget.amount, rule: .zeroAllowed))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Necessary Budget") {
                    MoneyField(label: "Amount", entry: $necessaryEntry)
                    Picker("Period", selection: $necessaryBudget.periodMap) {
                        ForEach(BudgetPeriod.allCases, id: \.intValue) { period in
                            Text(period.rawValue).tag(period.intValue)
                        }
                    }
                    if necessaryBudget.budgetPeriod == .custom {
                        LabeledContent("Days in Period") {
                            TextField("Days", value: $necessaryBudget.customPeriodDays, format: .number)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.numberPad)
                        }
                    }
                }

                Section("Discretionary Budget") {
                    MoneyField(label: "Amount", entry: $discretionaryEntry)
                    Picker("Period", selection: $discretionaryBudget.periodMap) {
                        ForEach(BudgetPeriod.allCases, id: \.intValue) { period in
                            Text(period.rawValue).tag(period.intValue)
                        }
                    }
                    if discretionaryBudget.budgetPeriod == .custom {
                        LabeledContent("Days in Period") {
                            TextField("Days", value: $discretionaryBudget.customPeriodDays, format: .number)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.numberPad)
                        }
                    }
                }
            }
            .navigationTitle("Set Budgets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        modelContext.rollback()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        guard let necessaryAmount = necessaryEntry.amount,
                              let discretionaryAmount = discretionaryEntry.amount else { return }
                        necessaryBudget.amount = necessaryAmount
                        discretionaryBudget.amount = discretionaryAmount
                        do {
                            try modelContext.save()
                        } catch {
                            print("Failed to save budgets: \(error)")
                        }
                        dismiss()
                    }
                    .disabled(necessaryEntry.amount == nil || discretionaryEntry.amount == nil)
                }
            }
        }
    }
}

/// Changes one budget's amount from the main screen.
struct BudgetAmountEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let budget: BudgetModel
    @State private var entry: MoneyEntry
    @FocusState private var isAmountFocused: Bool

    init(budget: BudgetModel) {
        self.budget = budget
        _entry = State(initialValue: MoneyEntry(amount: budget.amount, rule: .zeroAllowed))
    }

    var body: some View {
        NavigationStack {
            Form {
                MoneyField(label: "Amount", entry: $entry)
                    .focused($isAmountFocused)
            }
            .navigationTitle("Edit Budget")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { isAmountFocused = true }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let amount = entry.amount else { return }
                        budget.amount = amount
                        do {
                            try modelContext.save()
                        } catch {
                            print("Failed to save budget: \(error)")
                        }
                        dismiss()
                    }
                    .disabled(entry.amount == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
