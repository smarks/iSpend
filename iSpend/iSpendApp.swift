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

    /// What went wrong before the first screen, for that screen to say.
    @State private var startupProblem: String?

    init() {
        let context = sharedModelContainer.mainContext
        var problem: String?
        do {
            // Before the defaults, which are only for someone with no data.
            try Version1Data.bringOver(
                from: DataStore.defaults,
                into: context,
                isStoreKept: !sharedModelContainer.configurations.contains(where: \.isStoredInMemoryOnly)
            )
        } catch {
            print("Could not bring over the data from version 1: \(error)")
            problem = Message.version1DataFailed.text()
        }
        _startupProblem = State(initialValue: problem)
        startingData = StartingData(
            context: context,
            isSynced: sharedModelContainer.configurations.contains { $0.cloudKitContainerIdentifier != nil }
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView(startupProblem: $startupProblem)
                .environment(\.addStartingLists, startingData.addListsNow)
        }
        .modelContainer(sharedModelContainer)
    }
}
