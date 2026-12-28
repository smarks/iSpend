import CloudKit
import SwiftUI

struct CloudSyncStatusView: View {
    @Environment(SyncStatus.self) private var status

    private var symbol: String {
        guard status.isAvailable else { return "icloud.slash" }
        return status.hasProblem ? "exclamationmark.icloud" : "icloud"
    }

    private var symbolColor: Color {
        guard status.isAvailable else { return .red }
        return status.hasProblem ? .orange : .blue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(symbolColor)
                Text(status.isAvailable ? "iCloud Available" : "iCloud Unavailable")
                    .font(.headline)
            }

            Text(status.text)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if status.isSynced, let lastSync = status.lastSync {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundStyle(.secondary)
                    Text("Last sync: \(lastSync.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .task { await checkAccount() }
        .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in
            Task { await checkAccount() }
        }
    }

    private func checkAccount() async {
        #if DEBUG
        // Its account is the one the test chose.
        if ProcessInfo.processInfo.arguments.contains("--uitesting") { return }
        #endif
        await status.checkAccount()
    }
}

#Preview {
    CloudSyncStatusView()
        .padding()
        .environment(SyncStatus(isSynced: true, account: .available, defaults: .standard))
}
