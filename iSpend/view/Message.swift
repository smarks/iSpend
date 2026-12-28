//
//  Message.swift
//  iSpend
//

import SwiftUI

/// Messages the code picks at run time. Their wording is in Messages.xcstrings.
enum Message: String, CaseIterable {
    case budgetPeriodFailed
    case budgetSaveFailed
    case copied
    case deleteFailed
    case exportFailed
    case clipboardEmpty
    case exportNotDeleted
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
    case startingDataFailed
    case storeNotOpened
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

/// What went wrong without anyone asking for anything, for the main screen to
/// say. Shared by every window, so it is told once.
@MainActor
@Observable
final class AppProblem {
    var text: String?

    /// The first one stays until it is read: later ones tend to follow from it.
    func report(_ text: String) {
        if self.text == nil { self.text = text }
    }
}

extension View {
    /// Says what went wrong, until it is dismissed.
    ///
    /// - Parameter canShow: False while something covers this view, which would
    ///   keep the alert from appearing.
    func alert(problem: Binding<String?>, canShow: Bool = true) -> some View {
        alert(
            "Error", isPresented: .constant(canShow && problem.wrappedValue != nil), presenting: problem.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) { problem.wrappedValue = nil }
        } message: { text in
            Text(text)
        }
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
