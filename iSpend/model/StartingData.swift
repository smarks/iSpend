//
//  StartingData.swift
//  iSpend
//

import CoreData
import notify
import SwiftData
import SwiftUI

/// Puts the starting data in place without adding to what iCloud is about to
/// deliver, and removes the duplicates that devices still cause together.
@MainActor
final class StartingData {
    /// The part of an iCloud sync event that matters here.
    enum SyncStep {
        /// Something arrived, or nothing was there to arrive.
        case received
        /// iCloud cannot be reached now, or there is no account.
        case failed
    }

    /// How long an empty app waits for iCloud before it adds its own lists.
    nonisolated static let patience: Duration = .seconds(10)

    private let context: ModelContext
    private let problems: AppProblems
    /// A list was empty at launch and has not been filled yet.
    private(set) var isWaitingForLists = false
    private var timeout: Task<Void, Never>?
    private var observer: (any NSObjectProtocol)?

    /// - Parameter isSynced: Whether iCloud can add to the store of `context`.
    init(
        context: ModelContext, isSynced: Bool, patience: Duration = StartingData.patience, problems: AppProblems
    ) {
        self.context = context
        self.problems = problems
        if isSynced { observeSync() }
        report("add the budgets") { try DataStore.addMissingBudgets(in: context) }
        // Before iCloud has delivered, this store can hold old values, and a merge
        // could delete what another device has set or renamed since.
        if !isSynced { mergeDuplicates() }
        report("add the lists") {
            isWaitingForLists = try DataStore.isAnyListEmpty(in: context)
            if isSynced, isWaitingForLists {
                timeout = Task { [weak self] in
                    // Only a cancelled wait throws, and then the lists are there.
                    guard (try? await Task.sleep(for: patience)) != nil else { return }
                    self?.addListsNow()
                }
            } else {
                addListsNow()
            }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        timeout?.cancel()
    }

    func handle(_ step: SyncStep) {
        addListsNow()
        if step == .received { mergeDuplicates() }
    }

    /// Ends the wait. Also called before a person adds to a list, which would
    /// otherwise look like one that iCloud delivered.
    func addListsNow() {
        guard isWaitingForLists else { return }
        timeout?.cancel()
        report("add the lists") {
            try DataStore.addMissingLists(in: context)
            // Not if that failed, so that the next call tries again.
            isWaitingForLists = false
        }
    }

    private func mergeDuplicates() {
        report("merge the duplicates") { try DataStore.mergeDuplicates(in: context) }
    }

    private func observeSync() {
        observer = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = notification.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
                  let step = Self.step(type: event.type, hasEnded: event.endDate != nil, succeeded: event.succeeded)
            else { return }
            MainActor.assumeIsolated { self?.handle(step) }
        }
    }

    /// What a sync event means here, or nil if nothing.
    nonisolated static func step(
        type: NSPersistentCloudKitContainer.EventType, hasEnded: Bool, succeeded: Bool
    ) -> SyncStep? {
        guard hasEnded else { return nil }
        switch type {
        case .import: return succeeded ? .received : .failed
        case .setup: return succeeded ? nil : .failed
        default: return nil
        }
    }

    private func report(_ task: String, _ work: () throws -> Void) {
        do {
            try work()
        } catch {
            print("Could not \(task): \(error)")
            problems.report(.startingDataFailed, error.localizedDescription)
        }
    }
}

private struct AddStartingListsKey: EnvironmentKey {
    static let defaultValue: @MainActor () -> Void = {}
}

extension EnvironmentValues {
    /// Call before adding to a list: see `StartingData.addListsNow`.
    var addStartingLists: @MainActor () -> Void {
        get { self[AddStartingListsKey.self] }
        set { self[AddStartingListsKey.self] = newValue }
    }
}

extension ModelContainer {
    /// Whether iCloud can add to this store.
    var isSynced: Bool { configurations.contains { $0.cloudKitContainerIdentifier != nil } }

    /// Whether what is stored is still there when the app opens again.
    var isKept: Bool { !configurations.contains(where: \.isStoredInMemoryOnly) }
}

#if DEBUG
extension StartingData {
    /// Lets a UI test choose the moment of what otherwise just happens.
    func obeyUITests() {
        guard ProcessInfo.processInfo.arguments.contains("--uitesting") else { return }
        when("problem") { $0.problems.report(.startingDataFailed, "UI test") }
        when("synced-budget") {
            $0.context.insert(BudgetModel(type: NECESSARY, amount: 50))
            $0.handle(.received)
        }
    }

    private func when(_ name: String, _ action: @escaping @MainActor (StartingData) -> Void) {
        var token: Int32 = 0
        notify_register_dispatch("iSpend.uitesting.\(name)", &token, .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
    }
}
#endif
