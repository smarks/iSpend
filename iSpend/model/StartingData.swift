//
//  StartingData.swift
//  iSpend
//

import CoreData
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
    private let problem: AppProblem
    /// The lists were empty at launch and iCloud may still deliver them.
    private(set) var isWaitingForLists = false
    private var timeout: Task<Void, Never>?
    private var observer: (any NSObjectProtocol)?

    /// - Parameter isSynced: Whether iCloud can add to the store of `context`.
    init(
        context: ModelContext, isSynced: Bool, patience: Duration = StartingData.patience, problem: AppProblem
    ) {
        self.context = context
        self.problem = problem
        if isSynced { observeSync() }
        report("add the budgets") { try DataStore.addMissingBudgets(in: context) }
        // Before iCloud has delivered, this store can hold old values, and a merge
        // could delete what another device has set or renamed since.
        if !isSynced { mergeDuplicates() }
        report("add the lists") {
            if isSynced, try DataStore.isAnyListEmpty(in: context) {
                isWaitingForLists = true
                timeout = Task { [weak self] in
                    // Only a cancelled wait throws, and then the lists are there.
                    guard (try? await Task.sleep(for: patience)) != nil else { return }
                    self?.addListsNow()
                }
            } else {
                try DataStore.addMissingLists(in: context)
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
        isWaitingForLists = false
        timeout?.cancel()
        report("add the lists") { try DataStore.addMissingLists(in: context) }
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
            problem.report(Message.startingDataFailed.text(error.localizedDescription))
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
