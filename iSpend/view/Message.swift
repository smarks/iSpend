//
//  Message.swift
//  iSpend
//

import SwiftUI

/// Messages the code picks at run time. Their wording is in Messages.xcstrings.
enum Message: String, CaseIterable {
    case daysOutOfRange
    case importFailed
    case resetFailed
    case saveFailed
    case version1DataFailed

    func text(_ arguments: CVarArg...) -> String {
        Self.text(forKey: rawValue, arguments)
    }

    static func text(forKey key: String, _ arguments: [CVarArg] = []) -> String {
        String(format: Bundle.main.localizedString(forKey: key, value: nil, table: "Messages"), arguments: arguments)
    }
}

/// Says under a field why what is typed in it cannot be saved.
struct ProblemText: View {
    let text: String
    var color: Color = .red

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(color)
    }
}
