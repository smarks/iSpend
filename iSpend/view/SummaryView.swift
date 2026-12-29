//
//  SummaryView.swift
//  iSpend
//
//  Created by Spencer Marks on 8/24/24.
//

import Foundation
import SwiftData
import SwiftUI

struct SummaryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let expenses: [ExpenseModel]
    let budget: BudgetModel
    @Binding var problem: String?
    let editBudget: () -> Void

    var totalExpenses: Double {
        expenses.reduce(0) { $0 + $1.amount }
    }

    var balance: Double {
        budget.amount - totalExpenses
    }

    /// A budget of zero is one nobody has set.
    private var hasBudget: Bool { budget.amount > 0 }

    /// Red or green only when there is a budget to be over or under.
    static func balanceColor(spent: Double, budget: Double) -> Color {
        guard budget > 0 else { return .primary }
        return spent > budget ? .red : .green
    }

    private var balanceColor: Color {
        Self.balanceColor(spent: totalExpenses, budget: budget.amount)
    }

    private var progressBar: some View {
        let rawProgress = hasBudget ? totalExpenses / budget.amount : 0
        let clampedProgress = min(max(rawProgress, 0), 1.0)
        let barColor: Color = rawProgress < 0.6 ? .green : rawProgress < 0.9 ? .orange : .red
        return ProgressView(value: clampedProgress)
            .tint(barColor)
            .accessibilityLabel("Budget spent")
            .accessibilityValue(Text(rawProgress, format: .percent.precision(.fractionLength(0))))
            // Without a budget there is nothing to be a part of.
            .accessibilityHidden(!hasBudget)
            .animation(.easeInOut(duration: 0.3), value: clampedProgress)
    }

    var body: some View {
        VStack(spacing: 6) {
            // Each part takes a line of its own once the text is too large to share.
            // All but the last are full size, or they would shrink instead.
            ViewThatFits(in: .horizontal) {
                HStack {
                    periodTitle.fixedSize()
                    periodMenu.fixedSize()
                    Spacer()
                    periodDates.fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        periodTitle.fixedSize()
                        periodMenu.fixedSize()
                    }
                    periodDates.fixedSize()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    periodTitle
                    periodMenu
                    periodDates
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            figuresLayout {
                statColumn(label: "Spent", value: amountText(totalExpenses), color: balanceColor)
                Spacer()
                Button(action: editBudget) {
                    statColumn(label: "Budget ✎", spokenLabel: "Budget", value: amountText(budget.amount), color: .blue)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the budget for editing")
                Spacer()
                statColumn(
                    label: "Remaining",
                    value: hasBudget ? amountText(balance) : Text("No budget set"),
                    color: hasBudget ? balanceColor : .secondary
                )
            }

            progressBar
        }
    }

    /// Side by side, or stacked when a third of the width is too little to read.
    private var figuresLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
    }

    private var periodTitle: some View {
        Text("Budget Period:")
            .font(.subheadline)
            .fontWeight(.medium)
            .oneLine()
    }

    /// Stored as soon as it is picked.
    private var period: Binding<Int> {
        Binding {
            budget.periodMap
        } set: { newPeriod in
            do {
                try DataStore.allOrNothing(in: modelContext) { budget.periodMap = newPeriod }
            } catch {
                problem = Message.budgetPeriodFailed.text(error.localizedDescription)
            }
        }
    }

    private var periodMenu: some View {
        Picker("Period", selection: period) {
            ForEach(BudgetPeriod.allCases, id: \.intValue) { period in
                Text(period.label).tag(period.intValue)
            }
        }
        .pickerStyle(.menu)
        .font(.subheadline)
        .labelsHidden()
    }

    /// Breaks where it stands alone and is still too long, as with two years in it.
    private var periodDates: some View {
        Text(budget.periodLabel)
            .font(.subheadline)
            .fontWeight(.medium)
    }

    private func amountText(_ amount: Double) -> Text {
        Text(amount, format: .localCurrency)
    }

    private func statColumn(
        label: LocalizedStringKey, spokenLabel: LocalizedStringKey? = nil, value: Text, color: Color
    ) -> some View {
        VStack(alignment: .center, spacing: 2) {
            value
                .wholeAmount()
                .font(.body)
                .fontWeight(.bold)
                .foregroundColor(color)
            Text(label)
                .oneLine()
                .font(.caption)
                .foregroundStyle(.primary)
                .accessibilityLabel(Text(spokenLabel ?? label))
        }
        // All three alike, or they would not get the same width.
        .frame(maxWidth: .infinity, minHeight: smallestTapSide)
    }
}

extension DynamicTypeSize {
    /// A value beside its label, or under it at the largest text sizes.
    var labelAndValue: AnyLayout {
        isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout())
    }
}

/// The least width and height that Apple asks for in something to tap.
private let smallestTapSide: CGFloat = 44

extension View {
    /// For the label of a plain button, which otherwise takes a tap only on what
    /// is drawn: large enough, with the space around it.
    ///
    /// - Parameter isWide: False where several share a width that can be too small.
    func tappable(alignment: Alignment = .center, isWide: Bool = true) -> some View {
        frame(minWidth: isWide ? smallestTapSide : nil, minHeight: smallestTapSide, alignment: alignment)
            .contentShape(Rectangle())
    }

    /// Shrinks text that is a little too wide instead of breaking it.
    func oneLine(smallestScale: CGFloat = 0.7) -> some View {
        lineLimit(1).minimumScaleFactor(smallestScale)
    }

    /// Small enough for any amount: one that is cut short misleads.
    func wholeAmount() -> some View {
        oneLine(smallestScale: 0.3)
    }
}
