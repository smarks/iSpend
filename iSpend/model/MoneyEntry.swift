//
//  MoneyEntry.swift
//  iSpend
//

import Foundation

/// Why the text in a money field is not an amount that can be saved.
/// Each case names its message in Messages.xcstrings.
enum MoneyProblem: String, Error, CaseIterable {
    case missing
    case notANumber
    case negative
    case tooManyDecimals
    case zero
    case tooLarge
}

/// An amount of money while someone is typing it.
///
/// The text is kept exactly as typed and read in the user's region, so nothing
/// is reformatted under the cursor and nothing is guessed. An amount that has
/// not been edited keeps its stored value.
struct MoneyEntry: Equatable {
    /// Whether an empty field or a zero can be saved.
    enum Rule {
        /// An expense: more than zero.
        case moreThanZero
        /// A budget: empty counts as zero, which means no budget.
        case zeroAllowed
    }

    static let fractionDigits = 2
    static let limit: Decimal = 1_000_000_000

    var text: String

    private let rule: Rule
    private let locale: Locale
    private let storedAmount: Double
    private let storedText: String

    init(amount: Double, rule: Rule, locale: Locale = .current) {
        self.rule = rule
        self.locale = locale
        storedAmount = amount
        storedText = Self.editingText(for: amount, locale: locale)
        text = storedText
    }

    var isEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The amount to save, or the reason there is none.
    var result: Result<Double, MoneyProblem> {
        if text == storedText, !isEmpty, storedAmount > 0, storedAmount.isFinite {
            return .success(storedAmount)
        }
        return Self.parse(text, locale: locale).flatMap { amount in
            guard let amount, amount != 0 else {
                switch rule {
                case .zeroAllowed: return .success(0)
                case .moreThanZero: return .failure(isEmpty ? .missing : .zero)
                }
            }
            // Through the decimal's text, which gives the nearest Double.
            return .success(Double(amount.description) ?? 0)
        }
    }

    /// The amount to save, or nil while the text cannot be saved.
    var amount: Double? {
        try? result.get()
    }

    var problem: MoneyProblem? {
        guard case .failure(let problem) = result else { return nil }
        return problem
    }

    /// The text to start editing `amount` with: plain digits, and empty for
    /// zero so that typing never lands beside digits already in the field.
    static func editingText(for amount: Double, locale: Locale) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.roundingMode = .halfUp
        guard abs(amount) >= 0.005 else { return "" }
        return formatter.string(from: NSNumber(value: amount)) ?? ""
    }

    /// Reads `text` as an amount written in `locale`, or nil if it is empty.
    ///
    /// Thousands separators are accepted only where they belong, so "12,50" is
    /// refused in the United States instead of being read as 1250.
    static func parse(_ text: String, locale: Locale) -> Result<Decimal?, MoneyProblem> {
        let decimalSeparator = Character(locale.decimalSeparator ?? ".")
        let groupingSeparator = Character(locale.groupingSeparator ?? ",")
        let directionMarks: Set<Character> = ["\u{200E}", "\u{200F}", "\u{061C}"]

        var typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        typed.removeAll { directionMarks.contains($0) }
        if typed.isEmpty { return .success(nil) }

        // A symbol or a minus sign counts only at either end: "12$50" is not
        // a number.
        let isNegative = strip(minusSigns, from: &typed)
        for symbol in currencySymbols(for: locale) where strip([symbol], from: &typed) { break }
        let isNegativeInside = strip(minusSigns, from: &typed)

        // Split at the decimal separator. A point also works as one wherever
        // it is not the thousands separator.
        let separators: Set<Character> = groupingSeparator == "."
            ? [decimalSeparator] : [decimalSeparator, "."]
        let parts = typed.split(maxSplits: 1, omittingEmptySubsequences: false) { separators.contains($0) }
        guard let whole = wholeDigits(String(parts[0]), groupingSeparator: groupingSeparator, locale: locale) else {
            return .failure(.notANumber)
        }
        let fraction = parts.count > 1 ? digits(in: String(parts[1])) : ""
        guard let fraction, !(whole + fraction).isEmpty else { return .failure(.notANumber) }

        if isNegative || isNegativeInside { return .failure(.negative) }
        if fraction.count > fractionDigits { return .failure(.tooManyDecimals) }
        let plain = "\(whole.isEmpty ? "0" : whole).\(fraction.isEmpty ? "0" : fraction)"
        guard whole.count <= 30, let amount = Decimal(string: plain, locale: Locale(identifier: "en_US_POSIX")),
              amount < limit else {
            return .failure(.tooLarge)
        }
        return .success(amount)
    }

    /// How dollars can be marked beside a number, the longest way first.
    static func currencySymbols(for locale: Locale) -> [String] {
        [currencyFormatter(for: locale).currencySymbol ?? currencySign, currencyCode, currencySign]
    }

    private static let minusSigns = ["-", "\u{2212}"]

    /// Removes the first of `marks` found at either end of `text`, and the
    /// space beside it. Returns whether there was one.
    private static func strip(_ marks: [String], from text: inout String) -> Bool {
        for mark in marks {
            if text.hasPrefix(mark) {
                text.removeFirst(mark.count)
            } else if text.hasSuffix(mark) {
                text.removeLast(mark.count)
            } else {
                continue
            }
            text = text.trimmingCharacters(in: .whitespaces)
            return true
        }
        return false
    }

    /// The digits before the decimal separator, or nil if they are not a number.
    private static func wholeDigits(_ text: String, groupingSeparator: Character, locale: Locale) -> String? {
        let groups = text.split(omittingEmptySubsequences: false) { character in
            character == groupingSeparator
                || (groupingSeparator.isWhitespace && character.isWhitespace)
                || (groupingSeparator == "\u{2019}" && character == "'")
        }.map(String.init)
        if groups.count > 1 {
            // Three digits in the last group. The ones before it also have
            // three, except in regions that write 12,34,567.
            let formatter = NumberFormatter()
            formatter.locale = locale
            formatter.numberStyle = .decimal
            let isPaired = formatter.secondaryGroupingSize == 2
            let middleSizes = isPaired ? 2...3 : 3...3
            guard (1...3).contains(groups[0].count), groups[groups.count - 1].count == 3,
                  groups.dropFirst().allSatisfy({ middleSizes.contains($0.count) }) else { return nil }
        }
        return digits(in: groups.joined())
    }

    /// `text` in the digits 0 to 9, whatever script it is typed in, or nil if
    /// it holds anything else.
    static func digits(in text: String) -> String? {
        var plain = ""
        for character in text {
            guard character.unicodeScalars.allSatisfy({ $0.properties.numericType == .decimal }),
                  let value = character.wholeNumberValue else { return nil }
            plain.append(String(value))
        }
        return plain
    }
}
