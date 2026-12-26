import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct DataManagementView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) private var modelContext

    var expenses: [ExpenseModel]

    // Export
    @State private var showShareSheet = false
    @State private var exportURL: URL?

    // Resets
    @State private var showExpenseResetConfirm = false
    @State private var showBudgetResetConfirm = false
    @State private var showCategoryResetConfirm = false

    // Import
    @State private var showFileImporter = false
    @State private var pendingImportExpenses: [ExpenseModel] = []
    @State private var pendingFailedRows = 0
    @State private var showImportOptions = false
    @State private var importResultMessage = ""
    @State private var showImportResultAlert = false

    // Shared error
    @State private var showErrorAlert = false
    @State private var errorMessage = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Danger Zone") {
                    Button("Reset all expense data", role: .destructive) {
                        showExpenseResetConfirm = true
                    }
                    Button("Reset budget data", role: .destructive) {
                        showBudgetResetConfirm = true
                    }
                    Button("Reset categories and reflections", role: .destructive) {
                        showCategoryResetConfirm = true
                    }
                }

                Section("Export") {
                    if expenses.isEmpty {
                        Text("No data to export")
                            .foregroundStyle(.secondary)
                    } else {
                        Button {
                            exportData()
                        } label: {
                            Label("Export \(expenses.count) record(s)", systemImage: "square.and.arrow.up")
                        }
                    }
                }

                Section("Import") {
                    Button {
                        importFromClipboard()
                    } label: {
                        Label("Import from Clipboard", systemImage: "doc.on.clipboard")
                    }
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Import from File", systemImage: "doc.badge.plus")
                    }
                }
            }
            .navigationTitle("Data Management")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            // All modals at NavigationStack level to avoid SwiftUI single-modal-per-view limits.
            .confirmationDialog("Delete all expense data?", isPresented: $showExpenseResetConfirm, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    reset(DataStore.resetExpenses)
                }
            }
            .confirmationDialog("Reset both budgets?", isPresented: $showBudgetResetConfirm, titleVisibility: .visible) {
                Button("Reset", role: .destructive) {
                    reset(DataStore.resetBudgets)
                }
            } message: {
                Text("Both amounts go back to zero, and both periods to monthly.")
            }
            .confirmationDialog("Replace your categories and reflections with the original ones?", isPresented: $showCategoryResetConfirm, titleVisibility: .visible) {
                Button("Reset", role: .destructive) {
                    reset(DataStore.resetCategoriesAndReflections)
                }
            }
            .sheet(isPresented: $showShareSheet) {
                if let url = exportURL {
                    ActivityShareSheet(items: [url])
                        .ignoresSafeArea()
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                importFromFile(result: result)
            }
            .confirmationDialog(
                "Import \(pendingImportExpenses.count) record(s)?",
                isPresented: $showImportOptions,
                titleVisibility: .visible
            ) {
                Button("Replace all existing data") {
                    performImport(replace: true)
                }
                Button("Merge (skip duplicates)") {
                    performImport(replace: false)
                }
            } message: {
                Text("Replace deletes all current expenses first. Merge keeps existing data and skips duplicates (matched by name, date, and amount).")
            }
            .alert("Import Complete", isPresented: $showImportResultAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importResultMessage)
            }
            .alert("Error", isPresented: $showErrorAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
        }
    }

    // MARK: - Export

    private func exportData() {
        let csv = generateCSV(from: expenses)
        // Copy to clipboard so Import from Clipboard works immediately after
        UIPasteboard.general.setValue(csv, forPasteboardType: UTType.commaSeparatedText.identifier)
        UIPasteboard.general.string = csv
        do {
            exportURL = try makeCSVExportURL(csv: csv)
            showShareSheet = true
        } catch {
            errorMessage = "Export failed: \(error.localizedDescription)"
            showErrorAlert = true
        }
    }

    /// Writes CSV to a dated temp file and returns its URL for the share sheet.
    private func makeCSVExportURL(csv: String) throws -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ispend-\(formatter.string(from: Date())).csv")
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: - Import

    private func importFromClipboard() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            errorMessage = "No text found on the clipboard."
            showErrorAlert = true
            return
        }
        processImportContent(text)
    }

    private func importFromFile(result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            guard url.startAccessingSecurityScopedResource() else {
                errorMessage = "Could not access the selected file."
                showErrorAlert = true
                return
            }
            defer { url.stopAccessingSecurityScopedResource() }
            guard let content = try? String(contentsOf: url, encoding: .utf8) else {
                errorMessage = "Could not read the file. Make sure it's a plain-text CSV."
                showErrorAlert = true
                return
            }
            processImportContent(content)
        case .failure(let error):
            errorMessage = "File import failed: \(error.localizedDescription)"
            showErrorAlert = true
        }
    }

    private func processImportContent(_ content: String) {
        let (parsed, failedRows) = parseCSV(content)
        guard !parsed.isEmpty else {
            errorMessage = failedRows > 0
                ? "No valid expense data found. \(failedRows) row(s) could not be parsed."
                : "No expense data found."
            showErrorAlert = true
            return
        }
        pendingImportExpenses = parsed
        pendingFailedRows = failedRows
        showImportOptions = true
    }

    private func performImport(replace: Bool) {
        let failedRows = pendingFailedRows
        let expenses = pendingImportExpenses
        pendingImportExpenses = []
        pendingFailedRows = 0
        do {
            let count = try DataStore.importExpenses(expenses, replacing: replace, in: modelContext)
            var message = "\(count.inserted) record(s) imported."
            if count.skipped > 0 { message += " \(count.skipped) duplicate(s) skipped." }
            if failedRows > 0 { message += " \(failedRows) row(s) could not be parsed." }
            importResultMessage = message
            showImportResultAlert = true
        } catch {
            errorMessage = Message.importFailed.text(error.localizedDescription)
            showErrorAlert = true
        }
    }

    // MARK: - Resetting

    private func reset(_ action: (ModelContext) throws -> Void) {
        do {
            try action(modelContext)
            dismiss()
        } catch {
            errorMessage = Message.resetFailed.text(error.localizedDescription)
            showErrorAlert = true
        }
    }

    // generateCSV and parseCSV are defined in Utils.swift as free functions.
}

// MARK: - UIActivityViewController wrapper

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
