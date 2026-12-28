//
//  SyncStatus.swift
//  iSpend
//

import CloudKit
import CoreData
import Foundation

/// What is known about iCloud sync, from what iCloud itself reports.
@MainActor
@Observable
final class SyncStatus {
    enum Account: Equatable {
        case checking
        case available
        case unavailable
        case unknown(problem: String)
    }

    typealias Step = NSPersistentCloudKitContainer.EventType

    static let lastSyncKey = "LastSync"

    /// Whether the open store is one that iCloud syncs.
    let isSynced: Bool
    private(set) var account: Account
    /// When something was last sent or received without a problem.
    private(set) var lastSync: Date?
    /// What went wrong the last time, for each step that has not worked since.
    private var problems: [Step: String] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    init(isSynced: Bool, account: Account = .checking, defaults: UserDefaults) {
        self.isSynced = isSynced
        self.account = account
        self.defaults = defaults
        lastSync = defaults.object(forKey: Self.lastSyncKey) as? Date
    }

    /// Follows iCloud for as long as the app is open.
    func follow() {
        guard isSynced, observer == nil else { return }
        observer = NSPersistentCloudKitContainer.onSyncEvent { [weak self] event in
            self?.record(event.type, endedAt: event.endDate, succeeded: event.succeeded, error: event.error)
        }
    }

    func record(_ step: Step, endedAt end: Date?, succeeded: Bool, error: (any Error)? = nil) {
        guard let end else { return }
        guard succeeded else {
            problems[step] = Self.text(for: error)
            return
        }
        problems[step] = nil
        guard step != .setup else { return }
        // Nothing is sent or received unless the setup worked.
        problems[.setup] = nil
        lastSync = end
        defaults.set(end, forKey: Self.lastSyncKey)
    }

    func checkAccount() async {
        // An account says nothing about a store that is not synced.
        guard isSynced else { return }
        do {
            account = try await CKContainer.default().accountStatus() == .available ? .available : .unavailable
        } catch {
            account = .unknown(problem: error.localizedDescription)
        }
    }

    var isAvailable: Bool { isSynced && account == .available }

    var hasProblem: Bool { !problems.isEmpty }

    var text: String {
        guard isSynced else { return Message.syncOff.text() }
        switch account {
        case .checking: return Message.syncChecking.text()
        case .unavailable: return Message.syncOff.text()
        case .unknown(let problem): return Message.syncError.text(problem)
        case .available:
            if let problem = problems[.setup] ?? problems[.export] ?? problems[.import] { return problem }
            return (lastSync == nil ? Message.syncNotYet : Message.syncOn).text()
        }
    }

    // MARK: - What went wrong

    private static func text(for error: (any Error)?) -> String {
        guard let error else { return Message.syncFailed.text("") }
        let codes = cloudKitCodes(in: error as NSError)
        if codes.contains(.quotaExceeded) { return Message.syncStorageFull.text() }
        if codes.contains(.notAuthenticated) { return Message.syncSignIn.text() }
        let passing: Set<CKError.Code> = [
            .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy,
            .accountTemporarilyUnavailable
        ]
        if !codes.isDisjoint(with: passing) { return Message.syncUnreachable.text() }
        return Message.syncFailed.text(error.localizedDescription)
    }

    /// The codes of an error and of those inside it. A failed sync can be one
    /// error that holds another for each record.
    private static func cloudKitCodes(in error: NSError) -> Set<CKError.Code> {
        var codes: Set<CKError.Code> = []
        if error.domain == CKErrorDomain, let code = CKError.Code(rawValue: error.code) { codes.insert(code) }
        var inner = error.underlyingErrors
        if let partial = error.userInfo[CKPartialErrorsByItemIDKey] as? [AnyHashable: any Error] {
            inner += partial.values
        }
        for error in inner { codes.formUnion(cloudKitCodes(in: error as NSError)) }
        return codes
    }
}

extension NSPersistentCloudKitContainer {
    /// Calls `action` whenever a step of a sync starts or ends, until the
    /// returned observer is removed.
    static func onSyncEvent(_ action: @escaping @MainActor (Event) -> Void) -> any NSObjectProtocol {
        NotificationCenter.default.addObserver(
            forName: eventChangedNotification, object: nil, queue: .main
        ) { notification in
            guard let event = notification.userInfo?[eventNotificationUserInfoKey] as? Event else { return }
            MainActor.assumeIsolated { action(event) }
        }
    }
}

#if DEBUG
extension SyncStatus {
    /// Lets a UI test, whose store is never synced, see what a synced one shows.
    static func forUITests() -> SyncStatus? {
        guard ProcessInfo.processInfo.arguments.contains("--uitesting-synced") else { return nil }
        let status = SyncStatus(isSynced: true, account: .available, defaults: DataStore.defaults)
        whenUITest(says: "sync-worked") { [weak status] in
            status?.record(.export, endedAt: .now, succeeded: true)
        }
        whenUITest(says: "sync-failed") { [weak status] in
            status?.record(.export, endedAt: .now, succeeded: false, error: CKError(.quotaExceeded))
        }
        return status
    }
}
#endif
