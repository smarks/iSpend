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
    private let sharedModelContainer = DataStore.makeContainer()
    private let startingData: StartingData

    @State private var problems: AppProblems

    init() {
        let context = sharedModelContainer.mainContext
        let problems = AppProblems()
        let isStoreKept = sharedModelContainer.isKept
        if !isStoreKept { problems.report(.storeNotOpened) }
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
            isSynced: sharedModelContainer.isSynced,
            problems: problems
        )
        #if DEBUG
        problems.reportWhenUITestAsks()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView(problems: problems)
                .environment(\.addStartingLists, startingData.addListsNow)
        }
        .modelContainer(sharedModelContainer)
    }
}
