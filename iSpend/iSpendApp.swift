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

    init() {
        do {
            try DataStore.addMissingDefaults(in: sharedModelContainer.mainContext)
        } catch {
            print("Could not add the default data: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }
}
