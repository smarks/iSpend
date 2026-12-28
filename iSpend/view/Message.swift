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
    case syncFailed
    case syncNotOpened
    case syncNotYet
    case syncOff
    case syncOn
    case syncSignIn
    case syncStorageFull
    case syncUnreachable
    case version1DataFailed
    /// Not shown: words, separated by spaces, that mean a number in an expense's
    /// name is not its amount in dollars.
    case wordsNotForTheTotal

    func text(_ arguments: CVarArg...) -> String {
        Self.text(forKey: rawValue, arguments)
    }

    static func text(forKey key: String, _ arguments: [CVarArg] = []) -> String {
        String(format: Bundle.main.localizedString(forKey: key, value: nil, table: "Messages"), arguments: arguments)
    }
}

/// What went wrong without anyone asking for anything, for the main screen to
/// say. Shared by every window, so each problem is told once.
@MainActor
@Observable
final class AppProblems {
    /// Not read yet, oldest first.
    private(set) var texts: [String] = []
    private var reported: Set<Message> = []

    /// Says each kind only once until the app is opened again: what fails after
    /// every sync would otherwise keep interrupting.
    func report(_ message: Message, _ arguments: CVarArg...) {
        guard reported.insert(message).inserted else { return }
        texts.append(Message.text(forKey: message.rawValue, arguments))
    }

    func dismissFirst() {
        if !texts.isEmpty { texts.removeFirst() }
    }
}

extension View {
    /// Says what went wrong until it is dismissed, which clears `problem`. If
    /// there is another problem by then, that one is next.
    ///
    /// - Parameter canShow: False while something covers this view, which would
    ///   keep the alert from appearing.
    func alert(problem: Binding<String?>, canShow: Bool = true) -> some View {
        modifier(ProblemAlert(problem: problem, canShow: canShow))
    }
}

private struct ProblemAlert: ViewModifier {
    @Binding var problem: String?
    let canShow: Bool
    /// What the alert on the screen says.
    @State private var shown: String?

    private var wanted: String? { canShow ? problem : nil }

    func body(content: Content) -> some View {
        content
            .alert("Error", isPresented: isPresented, presenting: shown) { text in
                Button("OK", role: .cancel) {
                    if problem == text { problem = nil }
                }
            } message: { text in
                Text(text)
            }
            .onChange(of: wanted, initial: true) { update() }
            .onChange(of: shown) { if shown == nil { update() } }
    }

    private var isPresented: Binding<Bool> {
        Binding { shown != nil } set: { if !$0 { shown = nil } }
    }

    /// One step at a time, each in an update of its own: an alert has to go
    /// before the next can come, or SwiftUI sees no change.
    private func update() {
        Task { @MainActor in
            if shown == nil { shown = wanted } else if shown != wanted { shown = nil }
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
