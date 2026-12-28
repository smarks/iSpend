//
//  Utils.swift
//  iSpend
//
//  Created by Spencer Marks on 8/19/24.
//

import Foundation

/// Takes an amount of money out of a name: "Lunch 12.50" gives ("Lunch", 12.50),
/// and so does "Lunch 12,50" in France.
///
/// Only a number that is clearly money is taken: one with a dollar sign, or one
/// with cents at either end of the name. The 15 of "iPhone 15" stays, and so
/// does everything when there are two amounts or one that could be read wrongly.
func separateNumbersAndLetters(from input: String, locale: Locale = .current) -> (letters: String, number: Double?) {
    let whole = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let amounts = whole.matches(of: /[0-9]+([.,][0-9]+)*/).compactMap { match in
        moneyWritten(at: match.range, in: whole, locale: locale)
    }
    guard amounts.count == 1, let money = amounts.first,
          money.hasSymbol || money.range.lowerBound == whole.startIndex || money.range.upperBound == whole.endIndex
    else { return (whole, nil) }

    let letters = [whole[..<money.range.lowerBound], whole[money.range.upperBound...]]
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    return (letters.joined(separator: " "), money.amount)
}

/// The amount that the digits at `digits` stand for, and the range it takes up
/// with its dollar sign, or nil if they are not clearly money.
private func moneyWritten(
    at digits: Range<String.Index>, in text: String, locale: Locale
) -> (amount: Double, range: Range<String.Index>, hasSymbol: Bool)? {
    let number = text[digits]
    var range = digits
    let symbols = MoneyEntry.currencySymbols(for: locale)

    let before = text[..<digits.lowerBound]
    let beforeSpace = before[..<(before.lastIndex { !$0.isWhitespace }.map(before.index(after:)) ?? before.startIndex)]
    if let symbol = symbols.first(where: { symbol in
        beforeSpace.hasSuffix(symbol) && beforeSpace.dropLast(symbol.count).last?.isWhitespace != false
    }) {
        range = beforeSpace.index(beforeSpace.endIndex, offsetBy: -symbol.count)..<range.upperBound
    } else if beforeSpace.last?.isNumber == true, number.prefix(while: \.isNumber).count == 3 {
        // "1 250" may be one number or two, in any region.
        return nil
    }

    let after = text[digits.upperBound...]
    let afterSpace = after.drop(while: \.isWhitespace)
    if afterSpace.prefixMatch(of: /[0-9]{3}(?![0-9])/) != nil { return nil }
    if let symbol = symbols.first(where: { symbol in
        // The sign of "15 $ 999" belongs to the 999.
        afterSpace.hasPrefix(symbol)
            && afterSpace.dropFirst(symbol.count).prefixMatch(of: /\s+[0-9]|\S/) == nil
    }) {
        range = range.lowerBound..<afterSpace.index(afterSpace.startIndex, offsetBy: symbol.count)
    }

    // Standing alone, unlike the numbers of "v2.50", "€12.50", "-5" and "2.50m".
    let hasSymbol = range != digits
    let hasCents = number.dropLast(MoneyEntry.fractionDigits).last?.isNumber == false
    guard hasSymbol || hasCents,
          text[..<range.lowerBound].last?.isWhitespace != false,
          text[range.upperBound...].first?.isWhitespace != false,
          case .success(let parsed?) = MoneyEntry.parse(String(number), locale: locale),
          let amount = Double(parsed.description), amount > 0 else { return nil }
    return (amount, range, hasSymbol)
}
