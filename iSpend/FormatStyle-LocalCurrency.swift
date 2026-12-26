//
//  FormatStyle-LocalCurrency.swift
//  Revisit
//
//  Created by Spencer Marks on 5/9/24.
//

import Foundation

/// Every amount in the app is in US dollars, whatever the region. The region
/// only decides how a number is written, such as 12.50 or 12,50.
let currencyCode = "USD"
let currencySign = "$"

/// Writes amounts as `locale` does, for its symbol and where that goes.
func currencyFormatter(for locale: Locale) -> NumberFormatter {
    let formatter = NumberFormatter()
    formatter.locale = locale
    formatter.numberStyle = .currency
    formatter.currencyCode = currencyCode
    return formatter
}

extension FormatStyle where Self == FloatingPointFormatStyle<Double>.Currency {
    static var localCurrency: Self {
        .currency(code: currencyCode)
    }
}
