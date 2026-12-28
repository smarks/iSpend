import CloudKit
import SwiftData
import SwiftUI

struct CloudSyncStatusView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var iCloudAvailable: Bool = false
    @State private var statusMessage = Message.syncChecking.text()
    @State private var lastChange: Date? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: iCloudAvailable ? "icloud" : "icloud.slash")
                    .foregroundStyle(iCloudAvailable ? .blue : .red)
                Text(iCloudAvailable ? "iCloud Available" : "iCloud Unavailable")
                    .font(.headline)
            }

            Text(statusMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let lastChange {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundStyle(.secondary)
                    Text("Last change: \(lastChange, style: .time)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .onAppear {
            refreshStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)) { _ in
            lastChange = Date()
        }
    }

    private func refreshStatus() {
        // An account says nothing about a store that is not synced.
        guard modelContext.container.isSynced else {
            statusMessage = Message.syncOff.text()
            return
        }
        CKContainer.default().accountStatus { status, error in
            DispatchQueue.main.async {
                switch status {
                case .available:
                    self.iCloudAvailable = true
                case .noAccount, .restricted, .couldNotDetermine:
                    self.iCloudAvailable = false
                case .temporarilyUnavailable:
                    self.iCloudAvailable = false
                @unknown default:
                    self.iCloudAvailable = false
                }
                if let error {
                    self.statusMessage = Message.syncError.text(error.localizedDescription)
                } else {
                    self.statusMessage = (self.iCloudAvailable ? Message.syncOn : Message.syncOff).text()
                }
            }
        }
    }
}

#Preview {
    CloudSyncStatusView()
        .padding()
}
