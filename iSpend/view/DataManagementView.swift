import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct DataManagementView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) private var modelContext

    var expenses: [ExpenseModel]

    // Export
    #if targetEnvironment(macCatalyst)
    @State private var showFileExporter = false
    @State private var exportDocument: CSVDocument?
    #else
    @State private var showShareSheet = false
    @State private var exportURL: URL?
    #endif
    @State private var showCopiedAlert = false

    // Resets
    @State private var showExpenseResetConfirm = false
    @State private var showBudgetResetConfirm = false
    @State private var showCategoryResetConfirm = false

    // Import
    @State private var showFileImporter = false
    @State private var pendingImport = ExpenseCSV.Import()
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
                        Button {
                            UIPasteboard.general.string = ExpenseCSV.text(for: expenses)
                            showCopiedAlert = true
                        } label: {
                            Label("Copy as CSV", systemImage: "doc.on.doc")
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
            #if targetEnvironment(macCatalyst)
            // The share sheet stays blank inside a sheet on the Mac.
            .fileExporter(
                isPresented: $showFileExporter,
                document: exportDocument,
                contentType: .commaSeparatedText,
                defaultFilename: Self.exportName(on: Date())
            ) { result in
                exportDocument = nil
                if case .failure(let error) = result { showExportError(error) }
            }
            #else
            .sheet(isPresented: $showShareSheet, onDismiss: deleteExportedFile) {
                if let url = exportURL {
                    ActivityShareSheet(items: [url])
                        .ignoresSafeArea()
                }
            }
            #endif
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                importFromFile(result: result)
            }
            .confirmationDialog(
                "Import \(pendingImport.expenses.count) record(s)?",
                isPresented: $showImportOptions,
                titleVisibility: .visible
            ) {
                Button("Merge") {
                    performImport(replace: false)
                }
                if pendingImport.failures.isEmpty {
                    Button("Replace all existing data", role: .destructive) {
                        performImport(replace: true)
                    }
                }
            } message: {
                Text(importExplanation)
            }
            .alert("Copied", isPresented: $showCopiedAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(Message.copied.text())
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

    private func showExportError(_ error: Error) {
        errorMessage = Message.exportFailed.text(error.localizedDescription)
        showErrorAlert = true
    }

    #if targetEnvironment(macCatalyst)
    private func exportData() {
        exportDocument = CSVDocument(text: ExpenseCSV.text(for: expenses))
        showFileExporter = true
    }
    #else
    private func exportData() {
        do {
            let url = FileManager.default.temporaryDirectory.appending(path: Self.exportName(on: Date()))
            try ExpenseCSV.text(for: expenses).write(to: url, atomically: true, encoding: .utf8)
            exportURL = url
            showShareSheet = true
        } catch {
            showExportError(error)
        }
    }

    /// The history must not stay behind in a temporary folder once it is shared.
    private func deleteExportedFile() {
        guard let url = exportURL else { return }
        exportURL = nil
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            // Sharing can move it, and then nothing stays behind.
        } catch {
            errorMessage = Message.exportNotDeleted.text(error.localizedDescription)
            showErrorAlert = true
        }
    }
    #endif

    /// The same in every region, whatever its calendar.
    static func exportName(on date: Date) -> String {
        "ispend-\(date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())).csv"
    }

    // MARK: - Import

    private func importFromClipboard() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else {
            errorMessage = Message.clipboardEmpty.text()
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
                errorMessage = Message.fileNoAccess.text()
                showErrorAlert = true
                return
            }
            defer { url.stopAccessingSecurityScopedResource() }
            do {
                guard let content = Self.text(from: try Data(contentsOf: url)) else {
                    errorMessage = Message.csvEncoding.text()
                    showErrorAlert = true
                    return
                }
                processImportContent(content)
            } catch {
                errorMessage = Message.fileUnreadable.text(error.localizedDescription)
                showErrorAlert = true
            }
        case .failure(let error):
            errorMessage = Message.fileImportFailed.text(error.localizedDescription)
            showErrorAlert = true
        }
    }

    /// Reads UTF-8, and the UTF-16 that some spreadsheets save.
    static func text(from data: Data) -> String? {
        let isUTF16 = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        return String(data: data, encoding: isUTF16 ? .utf16 : .utf8)
    }

    private func processImportContent(_ content: String) {
        do {
            pendingImport = try ExpenseCSV.read(content)
        } catch let problem as ExpenseCSV.FileProblem {
            errorMessage = Message.text(forKey: problem.rawValue)
            showErrorAlert = true
            return
        } catch {
            errorMessage = error.localizedDescription
            showErrorAlert = true
            return
        }
        guard !pendingImport.expenses.isEmpty else {
            errorMessage = ([Message.csvNoExpenses.text()] + failureLines).joined(separator: "\n")
            showErrorAlert = true
            return
        }
        showImportOptions = true
    }

    /// The rows that could not be read, and why.
    private var failureLines: [String] {
        let shownRows = 3
        let failures = pendingImport.failures
        guard !failures.isEmpty else { return [] }
        return [Message.csvFailedRows.text(failures.count)]
            + failures.prefix(shownRows).map {
                Message.csvFailedRow.text($0.row, Message.text(forKey: $0.problem.rawValue))
            }
            + (failures.count > shownRows ? [Message.csvMoreRows.text(failures.count - shownRows)] : [])
    }

    private var importExplanation: String {
        var lines = failureLines
        if let assumed = pendingImport.assumedDate {
            lines.append(Message.csvAssumedDate.text(
                assumed.text, assumed.date.formatted(date: .long, time: .omitted)
            ))
        }
        lines.append(Message.csvMerge.text())
        lines.append(pendingImport.failures.isEmpty ? Message.csvReplace.text() : Message.csvNoReplace.text())
        return lines.joined(separator: "\n")
    }

    private func performImport(replace: Bool) {
        let file = pendingImport
        pendingImport = ExpenseCSV.Import()
        do {
            let count = try DataStore.importExpenses(file, replacing: replace, in: modelContext)
            var lines = [Message.importedCount.text(count.inserted)]
            if count.skipped > 0 { lines.append(Message.importSkipped.text(count.skipped)) }
            if !file.failures.isEmpty { lines.append(Message.csvFailedRows.text(file.failures.count)) }
            importResultMessage = lines.joined(separator: "\n")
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

}

#if targetEnvironment(macCatalyst)
// MARK: - File for the save dialog

private struct CSVDocument: FileDocument {
    static let readableContentTypes = [UTType.commaSeparatedText]

    let text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents,
              let text = String(data: contents, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.text = text
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
#else
// MARK: - UIActivityViewController wrapper

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
