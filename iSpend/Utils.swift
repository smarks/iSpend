//
//  Utils.swift
//  iSpend
//
//  Created by Spencer Marks on 8/19/24.
//

import Foundation

/// Parses a string and returns the text and the first number in it, written as
/// `locale` writes amounts. For example, "Lunch 12.50" returns ("Lunch", 12.50),
/// and so does "Lunch 12,50" in France.
///
/// A number that cannot be read for certain stays in the text.
func separateNumbersAndLetters(from input: String, locale: Locale = .current) -> (letters: String, number: Double?) {
    let whole = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let range = whole.firstRange(of: /[0-9]+([.,][0-9]+)*/) else { return (whole, nil) }

    var before = whole[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
    var after = whole[range.upperBound...].trimmingCharacters(in: .whitespaces)
    // "1 250" and "1'250" may be one number or two, in any region.
    let isCutOff = after.prefixMatch(of: /['’]?[0-9]{3}(?![0-9])/) != nil
    guard !isCutOff, case .success(let amount?) = MoneyEntry.parse(String(whole[range]), locale: locale) else {
        return (whole, nil)
    }

    // Take the currency symbol out with the number it belongs to, but not the
    // USD of "12 USDA steaks".
    for symbol in MoneyEntry.currencySymbols(for: locale) {
        if before.hasSuffix(symbol), before.dropLast(symbol.count).last?.isLetter != true {
            before.removeLast(symbol.count)
        } else if after.hasPrefix(symbol), after.dropFirst(symbol.count).first?.isLetter != true {
            after.removeFirst(symbol.count)
        } else {
            continue
        }
        break
    }
    let letters = [before, after].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    return (letters.joined(separator: " "), Double(amount.description))
}
