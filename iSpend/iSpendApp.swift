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

    @State private var problem: AppProblem

    init() {
        let context = sharedModelContainer.mainContext
        let problem = AppProblem()
        let isStoreKept = !sharedModelContainer.configurations.contains(where: \.isStoredInMemoryOnly)
        if !isStoreKept { problem.report(Message.storeNotOpened.text()) }
        do {
            // Before the defaults, which are only for someone with no data.
            try Version1Data.bringOver(
                from: DataStore.defaults,
                into: context,
                isStoreKept: isStoreKept
            )
        } catch {
            print("Could not bring over the data from version 1: \(error)")
            problem.report(Message.version1DataFailed.text())
        }
        _problem = State(initialValue: problem)
        startingData = StartingData(
            context: context,
            isSynced: sharedModelContainer.configurations.contains { $0.cloudKitContainerIdentifier != nil },
            problem: problem
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView(problem: problem)
                .environment(\.addStartingLists, startingData.addListsNow)
        }
        .modelContainer(sharedModelContainer)
    }
}
