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
/// Takes only a number with a dollar sign, or one with cents, as the region
/// writes them, at either end of the name. The 15 of "iPhone 15" stays. So does
/// everything when there are two amounts, another currency, the price of one of
/// several, or a number that may be a part of a longer one, a range or less
/// than zero.
func separateNumbersAndLetters(from input: String, locale: Locale = .current) -> (letters: String, number: Double?) {
    let whole = input.trimmingCharacters(in: .whitespacesAndNewlines)
    var signs = MoneyEntry.currencySymbols(for: locale)
    var text = whole
    // Some regions have a sign with a space in it, "$ US": make it one word.
    for (index, sign) in signs.enumerated() where sign.contains(where: \.isWhitespace) {
        signs[index] = sign.filter { !$0.isWhitespace }
        text = String(text.map { $0.isWhitespace ? " " : $0 })
            .replacingOccurrences(of: String(sign.map { $0.isWhitespace ? " " : $0 }), with: signs[index])
    }
    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    let amounts = words.indices.compactMap { AmountInWords(at: $0, of: words, signs: signs, locale: locale) }
    guard amounts.count == 1, let money = amounts.first, !money.isDoubtful, money.amount > 0,
          money.hasSign || money.range.lowerBound == 0 || money.range.upperBound == words.count - 1
    else { return (whole, nil) }

    let rest = words[..<money.range.lowerBound] + words[(money.range.upperBound + 1)...]
    let letters = rest.joined(separator: " ")
    // Another currency may belong to the number, and cents, as in "45.00, tip
    // 9.00", are a second amount.
    guard !rest.contains(where: { word in
        word.contains(where: \.isCurrencySymbol) || Locale.commonISOCurrencyCodes.contains(word)
            || word.contains(/[0-9][.,][0-9]{2}(?![0-9])/)
    }), !isNotTheTotal(letters) else { return (whole, nil) }
    return (letters, money.amount)
}

/// Whether the rest of a name says that its number is the price of one, as in
/// "2x", "(x2)", "2 X", "@ 2" and "each", or is in euros. "iPhone X", "4x4" and
/// "2XL" do not.
private func isNotTheTotal(_ letters: String) -> Bool {
    let countFirst = /[0-9][x×](?![0-9]|l\b)|[0-9] [x×](?![^\s)])/.ignoresCase().wordBoundaryKind(.simple)
    let countLast = /(^|[^0-9a-z])[x×@] ?[0-9]/.ignoresCase()
    if letters.contains(countFirst) || letters.contains(countLast) || letters.contains(/(^|\s)x(\s|$)/) { return true }
    let telling = Set(Message.wordsNotForTheTotal.text().split(separator: " ").map(String.init))
    return letters.lowercased().split(separator: " ").contains { word in
        telling.contains(word.trimmingCharacters(in: .punctuationCharacters))
    }
}

/// A number among the words of a name that has a dollar sign or cents.
private struct AmountInWords {
    let amount: Double
    /// The words it takes up, with its signs.
    let range: ClosedRange<Int>
    let hasSign: Bool
    /// Whether the words beside it could make it another amount.
    let isDoubtful: Bool

    init?(at index: Int, of words: [String], signs: [String], locale: Locale) {
        var number = words[index]
        let signBefore = signs.first { number.hasPrefix($0) }
        if let signBefore { number.removeFirst(signBefore.count) }
        let signAfter = signs.first { number.hasSuffix($0) }
        if let signAfter { number.removeLast(signAfter.count) }
        guard number.wholeMatch(of: /[0-9]+([.,][0-9]+)*/) != nil,
              case .success(let parsed?) = MoneyEntry.parse(number, locale: locale),
              let amount = Double(parsed.description) else { return nil }

        func isSign(_ position: Int) -> Bool { words.indices.contains(position) && signs.contains(words[position]) }
        let hasSpacedSignBefore = isSign(index - 1)
        let hasSpacedSignAfter = isSign(index + 1)
        let range = (hasSpacedSignBefore ? index - 1 : index)...(hasSpacedSignAfter ? index + 1 : index)
        let hasSign = signBefore != nil || signAfter != nil || range.count > 1
        let separator = number.dropLast(MoneyEntry.fractionDigits).last
        let hasCents = separator.map(String.init) == locale.decimalSeparator
        guard hasSign || hasCents else { return nil }

        let before = range.lowerBound > 0 ? words[range.lowerBound - 1] : ""
        let after = range.upperBound < words.count - 1 ? words[range.upperBound + 1] : ""
        func startsWithThreeDigits(_ word: String) -> Bool { word.prefix(while: \.isNumber).count == 3 }

        // "Refund - $5", "$5 - 10", "12.50 %" and "2 @ 3.50".
        let isPartOfMore = before.last == "@" || [before.last, after.first].compactMap { $0 }.contains { character in
                character.isMathSymbol || "-\u{2010}\u{2011}–—%#/*".contains(character)
            }
        // "1 250,99", "15 $ 999" and "12 50 $".
        let mayStartEarlier = before.last?.isNumber == true && (
            hasSpacedSignBefore || (hasSpacedSignAfter && !hasCents)
                || (signBefore == nil && startsWithThreeDigits(number)))
        // "$1 250" and "12 $ 2".
        let mayGoOn = after.first?.isNumber == true && (hasSpacedSignAfter || startsWithThreeDigits(after))
        // "12 $ CA" is in another country's dollars, but not "5$ de café".
        let isElsewhere = (signAfter != nil || hasSpacedSignAfter) && after == after.uppercased()
            && Locale.Region.isoRegions.contains(Locale.Region(after))

        self.amount = amount
        self.range = range
        self.hasSign = hasSign
        isDoubtful = isPartOfMore || mayStartEarlier || mayGoOn || isElsewhere
    }
}
