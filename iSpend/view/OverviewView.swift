//
//  OverviewView.swift
//  iSpend
//

import SwiftUI

/// Which expenses the Overview counts.
enum OverviewSpan: String {
    case thisPeriod
    case allTime

    /// Where the choice is remembered.
    static let key = "OverviewSpan"
}

struct OverviewView: View {
    let necessaryExpenses: [ExpenseModel]
    let discretionaryExpenses: [ExpenseModel]
    let necessaryExpensesInPeriod: [ExpenseModel]
    let discretionaryExpensesInPeriod: [ExpenseModel]

    /// The dates each budget covers now, as text. Nil while there is no budget.
    let necessaryPeriod: String?
    let discretionaryPeriod: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(OverviewSpan.key, store: DataStore.defaults) private var span = OverviewSpan.thisPeriod

    private var activeNecessary: [ExpenseModel] {
        span == .allTime ? necessaryExpenses : necessaryExpensesInPeriod
    }

    private var activeDiscretionary: [ExpenseModel] {
        span == .allTime ? discretionaryExpenses : discretionaryExpensesInPeriod
    }

    private var necessaryTotal: Double {
        activeNecessary.reduce(0) { $0 + $1.amount }
    }

    private var discretionaryTotal: Double {
        activeDiscretionary.reduce(0) { $0 + $1.amount }
    }

    private var grandTotal: Double {
        necessaryTotal + discretionaryTotal
    }

    private var totalCount: Int {
        activeNecessary.count + activeDiscretionary.count
    }

    var body: some View {
        VStack(spacing: 8) {
            // Each figure takes a line of its own once the text is too large to share.
            // All but the last are full size, or they would shrink instead.
            ViewThatFits(in: .horizontal) {
                HStack {
                    grandFigures.fixedSize()
                    Spacer()
                    VStack(alignment: .trailing, spacing: 8) { typeFigures(in: HStackLayout(spacing: 4)) }
                        .fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    grandFigures.fixedSize()
                    typeFigures(in: HStackLayout(spacing: 4)).fixedSize()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 8) {
                    grandFigures
                    typeFigures(in: VStackLayout(alignment: .leading, spacing: 0))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Segments keep their small text whatever the text size.
            if dynamicTypeSize.isAccessibilitySize {
                spanPicker
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                spanPicker
                    .pickerStyle(.segmented)
                    .controlSize(.large)
            }

            if span == .thisPeriod, let necessaryPeriod, let discretionaryPeriod {
                Self.periodText(necessary: necessaryPeriod, discretionary: discretionaryPeriod)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var spanPicker: some View {
        Picker("Expenses to count", selection: $span) {
            Text("This period").tag(OverviewSpan.thisPeriod)
            Text("All time").tag(OverviewSpan.allTime)
        }
        .labelsHidden()
    }

    /// The dates the total covers: those of each budget, unless both have the same.
    static func periodText(necessary: String, discretionary: String) -> Text {
        necessary == discretionary
            ? Text(verbatim: necessary)
            : Text("The budgets cover different periods. Necessary: \(necessary). Discretionary: \(discretionary).")
    }

    private var grandFigures: some View {
        VStack(alignment: .leading, spacing: 2) {
            amount(grandTotal)
                .font(.title2)
                .fontWeight(.bold)
            Text("\(totalCount) expenses")
                .font(.caption)
                .contentTransition(.numericText())
                .animation(.easeInOut(duration: 0.2), value: totalCount)
        }
    }

    /// What each type of expense comes to, its name and amount laid out in `layout`.
    @ViewBuilder
    private func typeFigures(in layout: some Layout) -> some View {
        layout {
            Text("Necessary").oneLine()
            amount(necessaryTotal).fontWeight(.medium)
        }
        .font(.caption)
        layout {
            Text("Discretionary").oneLine()
            amount(discretionaryTotal).fontWeight(.medium)
        }
        .font(.caption)
    }

    private func amount(_ total: Double) -> some View {
        Text(total, format: .localCurrency)
            .wholeAmount()
            .contentTransition(.numericText())
            .animation(.easeInOut(duration: 0.2), value: total)
    }
}
