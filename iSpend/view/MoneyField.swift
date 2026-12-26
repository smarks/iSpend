//
//  MoneyField.swift
//  iSpend
//

import SwiftUI

/// The one field for typing an amount of money, used wherever the app asks for
/// one. It says what is wrong under the field while the text cannot be saved.
struct MoneyField: View {
    let label: LocalizedStringKey
    @Binding var entry: MoneyEntry

    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            rowLayout {
                Text(label)
                    .accessibilityHidden(true)
                amountWithSymbol
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .contentShape(Rectangle())
            .onTapGesture { isFocused = true }
            if let problem = entry.problem {
                Text(message(for: problem))
                    .font(.footnote)
                    .foregroundStyle(problem == .missing ? Color.secondary : Color.red)
                    .accessibilityIdentifier("money-problem")
            }
        }
    }

    /// Beside the label, or under it at the largest text sizes.
    private var rowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout())
    }

    /// The field is as wide as what is typed in it, so the symbol sits against
    /// the number and has its own space however long the number gets.
    private var amountWithSymbol: some View {
        HStack(spacing: 2) {
            if isSymbolFirst { symbol }
            Text(verbatim: entry.text.isEmpty ? placeholder : entry.text)
                .lineLimit(1)
                .padding(.leading, 4)
                .hidden()
                .overlay {
                    TextField(label, text: $entry.text, prompt: Text(verbatim: placeholder))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($isFocused)
                        .accessibilityLabel(label)
                        .accessibilityIdentifier("money-field")
                }
            if !isSymbolFirst { symbol }
        }
    }

    private var symbol: some View {
        Text(verbatim: currencyFormatter(for: locale).currencySymbol)
            .foregroundStyle(.secondary)
            .fixedSize()
            .accessibilityHidden(true)
    }

    /// Whether this region writes the symbol before the number.
    private var isSymbolFirst: Bool {
        let format = currencyFormatter(for: locale).positiveFormat ?? ""
        guard let symbol = format.firstIndex(of: "¤"), let number = format.firstIndex(of: "0") else { return true }
        return symbol < number
    }

    private func example(_ amount: Double) -> String {
        amount.formatted(.number.precision(.fractionLength(MoneyEntry.fractionDigits)).locale(locale))
    }

    private var placeholder: String { example(0) }

    private func message(for problem: MoneyProblem) -> String {
        let format = Bundle.main.localizedString(forKey: problem.rawValue, value: nil, table: "Money")
        switch problem {
        case .notANumber:
            return String(format: format, example(12.5))
        case .tooManyDecimals:
            return String(format: format, MoneyEntry.fractionDigits)
        case .tooLarge:
            return String(format: format, MoneyEntry.limit.formatted(.currency(code: currencyCode).precision(.fractionLength(0)).locale(locale)))
        case .missing, .negative, .zero:
            return format
        }
    }
}
