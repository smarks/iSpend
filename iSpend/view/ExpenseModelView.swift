//
//  ExpenseModelView.swift
//  iSpend
//
//  Created by Spencer Marks on 8/19/24.
//

import Foundation
import SwiftData
import SwiftUI

struct ExpenseModelView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let expenseModel: ExpenseModel
    var isInPeriod: Bool = true

    static let dotWidth: CGFloat = 7

    /// Whether a quarter of the width is too little to read. The headings follow
    /// the rows in this.
    static func isStacked(_ textSize: DynamicTypeSize, _ width: UserInterfaceSizeClass?) -> Bool {
        textSize.isAccessibilitySize || (width == .compact && textSize >= .xxLarge)
    }

    /// The arrow that says a row opens. The headings hold the same space.
    static var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
    }

    /// What the dot and the dimming show, for VoiceOver.
    static func spokenValue(of expense: ExpenseDraft, isInPeriod: Bool) -> Text {
        let priority = expense.isPriorityChosen
            ? Text("Priority: \(Text(ExpenseDraft.label(forPriority: expense.priority)))")
            : Text("No priority")
        return isInPeriod ? priority : Text("\(priority), outside the budget period")
    }

    private var priorityColor: Color {
        switch expenseModel.discretionaryValue {
        case 1:     return .green
        case 2:     return Color(red: 0.6, green: 0.8, blue: 0.2)   // lime
        case 3:     return .yellow
        case 4:     return .orange
        case 5:     return Color(red: 0.95, green: 0.5, blue: 0.2)  // dark orange
        case 6:     return Color(red: 0.95, green: 0.35, blue: 0.3) // warm red
        default:    return .red
        }
    }

    var body: some View {
        HStack {
            Circle()
                .fill(priorityColor)
                .frame(width: Self.dotWidth, height: Self.dotWidth)

            if Self.isStacked(dynamicTypeSize, horizontalSizeClass) { stacked } else { columns }

            Self.chevron
        }
        .contentShape(Rectangle())
        .opacity(isInPeriod ? 1.0 : 0.35)
    }

    private var columns: some View {
        Group {
            date
            name
            category
            amount
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// For text too large for the columns.
    private var stacked: some View {
        VStack(alignment: .leading, spacing: 2) {
            name.fontWeight(.semibold)
            category
            ViewThatFits(in: .horizontal) {
                HStack {
                    date.fixedSize()
                    Spacer()
                    amount.fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    date
                    amount
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var date: some View {
        Text(expenseModel.date, format: .dateTime.month(.twoDigits).day(.twoDigits))
            .font(.caption)
            .oneLine()
    }

    private var name: some View {
        Text(expenseModel.name).font(.caption)
    }

    private var category: some View {
        Text(expenseModel.categoryLabel).font(.caption)
    }

    private var amount: some View {
        Text(expenseModel.amount, format: .localCurrency)
            .font(.caption)
            .wholeAmount()
    }
}
