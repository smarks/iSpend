//
//  Utils.swift
//  iSpend
//
//  Created by Spencer Marks on 8/19/24.
//

import Foundation

/// Parses a string and returns the non-numeric text and the first number found.
/// For example, "Lunch 12.50" returns ("Lunch", 12.50).
func separateNumbersAndLetters(from input: String) -> (letters: String, number: Double?) {
    let numberPattern = "[0-9]+(?:\\.[0-9]+)?"
    let regex = try? NSRegularExpression(pattern: numberPattern, options: [])
    let matches = regex?.matches(in: input, options: [], range: NSRange(location: 0, length: input.utf16.count))

    var numberString: String?
    if let match = matches?.first, let range = Range(match.range, in: input) {
        numberString = String(input[range])
    }

    let number = numberString.flatMap { Double($0) }
    var letters = input.replacingOccurrences(of: numberString ?? "", with: "")
    // Strip the currency symbol left behind after extracting the number
    let currencySymbols = CharacterSet(charactersIn: currencySign)
    letters = letters.trimmingCharacters(in: currencySymbols.union(.whitespacesAndNewlines))

    return (letters, number)
}
