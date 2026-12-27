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
    let expenseModel: ExpenseModel
    var isInPeriod: Bool = true

    static let dotWidth: CGFloat = 7

    /// The arrow that says a row opens. The headings hold the same space.
    static var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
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

            Text(expenseModel.date, format: .dateTime.month(.twoDigits).day(.twoDigits))
                .fontWeight(.regular).font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(expenseModel.name)
                .fontWeight(.regular).font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(expenseModel.categoryLabel)
                .fontWeight(.regular).font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(expenseModel.amount, format: .localCurrency)
                .fontWeight(.regular).font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)

            Self.chevron
        }
        .contentShape(Rectangle())
        .opacity(isInPeriod ? 1.0 : 0.35)
    }
}
