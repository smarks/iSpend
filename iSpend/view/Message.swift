//
//  Message.swift
//  iSpend
//

import SwiftUI

/// Messages the code picks at run time. Their wording is in Messages.xcstrings.
enum Message: String, CaseIterable {
    case copied
    case exportFailed
    case clipboardEmpty
    case fileNoAccess
    case fileUnreadable
    case fileImportFailed
    case csvNoExpenses
    case importedCount
    case importSkipped
    case csvAssumedDate
    case csvEncoding
    case csvFailedRow
    case csvFailedRows
    case csvMerge
    case csvMoreRows
    case csvNoReplace
    case csvReplace
    case daysOutOfRange
    case importFailed
    case listSaveFailed
    case listTextMissing
    case listTextNone
    case listTextTaken
    case resetFailed
    case saveFailed
    case syncChecking
    case syncError
    case syncOff
    case syncOn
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
