//
//  DiscardGuard.swift
//  iSpend
//

import SwiftUI

/// The Cancel button for a screen that edits a draft. It closes the screen at
/// once when nothing has changed, and asks first when something has.
struct CancelEditingButton: View {
    let hasChanges: Bool
    let close: () -> Void

    @State private var isAsking = false

    var body: some View {
        Button("Cancel") {
            if hasChanges { isAsking = true } else { close() }
        }
        .confirmationDialog("Discard your changes?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Discard Changes", role: .destructive, action: close)
            Button("Keep Editing", role: .cancel) { }
        }
    }
}
