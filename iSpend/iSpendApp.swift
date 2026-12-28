//
//  iExpenseApp.swift
//  iSpend
//
//  Original code created by Paul Hudson on 01/11/2021.
//  Extended by Spencer Marks starting on 07/25/2023
//

import SwiftData
import SwiftUI

@main
struct iSpendApp: App {
    private let sharedModelContainer: ModelContainer
    private let startingData: StartingData

    @State private var problems: AppProblems
    @State private var syncStatus: SyncStatus

    init() {
        let (container, openingProblem) = DataStore.makeContainer()
        sharedModelContainer = container
        // First, so that it misses nothing iCloud reports.
        var syncStatus = SyncStatus(isSynced: container.isSynced, defaults: DataStore.defaults)
        syncStatus.follow()
        let context = container.mainContext
        let problems = AppProblems()
        let isStoreKept = container.isKept
        if let openingProblem { problems.report(openingProblem) }
        do {
            // Before the defaults, which are only for someone with no data.
            try Version1Data.bringOver(
                from: DataStore.defaults,
                into: context,
                isStoreKept: isStoreKept
            )
        } catch {
            print("Could not bring over the data from version 1: \(error)")
            problems.report(.version1DataFailed)
        }
        _problems = State(initialValue: problems)
        startingData = StartingData(
            context: context,
            isSynced: container.isSynced,
            problems: problems
        )
        #if DEBUG
        startingData.obeyUITests()
        syncStatus = SyncStatus.forUITests() ?? syncStatus
        #endif
        _syncStatus = State(initialValue: syncStatus)
    }

    var body: some Scene {
        WindowGroup {
            ContentView(problems: problems)
                .environment(\.addStartingLists, startingData.addListsNow)
                .environment(syncStatus)
        }
        .modelContainer(sharedModelContainer)
    }
}
