//
//  EditableListManager.swift
//  iSpend
//
//  A reusable component for managing editable lists (categories, reflections)
//

import SwiftUI
import SwiftData

struct EditableListManager: View {
    let title: LocalizedStringKey
    let itemType: Int
    let placeholder: LocalizedStringKey

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.addStartingLists) private var addStartingLists
    @Query private var items: [EditableListItem]

    @State private var newItemText = ""
    @State private var editMode: EditMode = .inactive
    @State private var saveProblem: String?
    @State private var unsaved = UnsavedTexts()
    @State private var hasFailed = false

    init(title: LocalizedStringKey, itemType: Int, placeholder: LocalizedStringKey = "New Item") {
        self.title = title
        self.itemType = itemType
        self.placeholder = placeholder
        let type = itemType
        _items = Query(filter: #Predicate<EditableListItem> { $0.type == type })
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(items, id: \.persistentModelID) { item in
                    EditableListRow(
                        item: item,
                        others: items.filter { $0 !== item }.map(\.text),
                        saveProblem: $saveProblem,
                        unsaved: $unsaved
                    )
                }
                .onDelete(perform: deleteItems)

                if editMode == .inactive {
                    AddNewItemRow(text: $newItemText, placeholder: placeholder, problem: newItemProblem) {
                        addItem()
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarLeading) {
                    Button("Done", action: finish)
                    // Otherwise there is no way out while nothing can be saved.
                    if hasFailed, hasUnsavedText {
                        CancelEditingButton(hasChanges: true, close: discard)
                    }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    EditButton()
                }
            }
            .environment(\.editMode, $editMode)
            .alert(problem: $saveProblem)
        }
        .interactiveDismissDisabled(hasUnsavedText)
        .onChange(of: saveProblem) { if saveProblem != nil { hasFailed = true } }
    }

    private var hasUnsavedText: Bool { items.contains(where: unsaved.contains) || !newItemText.isEmpty }

    /// Saves what is still being typed first: once this screen has gone, nothing
    /// can say that it failed. A text that is refused is let go, since the
    /// reason stands under it.
    private func finish() {
        do {
            try unsaved.save(items, in: modelContext)
        } catch {
            saveProblem = Message.listSaveFailed.text(error.localizedDescription)
            return
        }
        addItem()
        if saveProblem == nil { dismiss() }
    }

    private func discard() {
        // The row being typed in saves only what is in here.
        unsaved = UnsavedTexts()
        dismiss()
    }

    /// Nothing typed yet is no problem here.
    private var newItemProblem: Message? {
        guard !newItemText.isEmpty else { return nil }
        return DataStore.problem(withListText: newItemText, type: itemType, beside: items.map(\.text))
    }

    private func addItem() {
        guard !newItemText.isEmpty, newItemProblem == nil else { return }
        addStartingLists()
        do {
            let text = newItemText.trimmingCharacters(in: .whitespacesAndNewlines)
            try DataStore.allOrNothing(in: modelContext) {
                _ = try DataStore.addToList(text, type: itemType, in: modelContext)
            }
            newItemText = ""
        } catch {
            saveProblem = Message.listSaveFailed.text(error.localizedDescription)
        }
    }

    private func deleteItems(at offsets: IndexSet) {
        do {
            try DataStore.delete(offsets.map { items[$0] }, fromListOf: itemType, in: modelContext)
        } catch {
            saveProblem = Message.deleteFailed.text(error.localizedDescription)
        }
    }
}

/// What was typed for the items of a list and is not stored yet. The rows hold
/// none of it, since a row that is scrolled away forgets what it holds.
struct UnsavedTexts {
    private var texts: [PersistentIdentifier: String] = [:]

    /// The text to show: as typed, or else as stored. So a rename from another
    /// device shows, unless something was typed here.
    subscript(item: EditableListItem) -> String {
        get { texts[item.persistentModelID] ?? item.storedText ?? "" }
        set { texts[item.persistentModelID] = newValue == item.storedText ? nil : newValue }
    }

    func contains(_ item: EditableListItem) -> Bool {
        guard let text = texts[item.persistentModelID], let storedText = item.storedText else { return false }
        return text != storedText
    }

    /// Saves what the list takes, in as many rounds as it needs: one text can
    /// free the name that another waits for.
    mutating func save(_ items: [EditableListItem], in context: ModelContext) throws {
        var waiting = items.filter(contains)
        var count: Int
        repeat {
            count = waiting.count
            for item in waiting { try save(item, in: context) }
            waiting = waiting.filter(contains)
        } while waiting.count < count
    }

    /// Keeps the text here if the list refuses it or it cannot be stored.
    mutating func save(_ item: EditableListItem, in context: ModelContext) throws {
        guard contains(item) else { return }
        let text = self[item].trimmingCharacters(in: .whitespacesAndNewlines)
        // Spaces around it are not kept, so with only those there is no change.
        let isStored = try text == item.storedText || DataStore.rename(item, to: text, in: context)
        if isStored { texts[item.persistentModelID] = nil }
    }
}

private extension EditableListItem {
    /// Nil once the item is gone: deleted by another device, or merged away.
    var storedText: String? { !isDeleted && modelContext != nil ? text : nil }
}

struct EditableListRow: View {
    let item: EditableListItem
    /// The other texts in the list.
    let others: [String]
    @Binding var saveProblem: String?
    @Binding var unsaved: UnsavedTexts
    @FocusState private var isFocused: Bool
    @Environment(\.modelContext) private var modelContext

    /// Stays, with the text as typed, until it is put right. The stored text is
    /// kept meanwhile.
    private var problem: Message? {
        guard unsaved.contains(item) else { return nil }
        return DataStore.problem(withListText: unsaved[item], type: item.type, beside: others)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Item", text: $unsaved[item])
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit {
                    saveChanges()
                }
                .onChange(of: isFocused) { _, newValue in
                    if !newValue {
                        saveChanges()
                    }
                }
            if let problem { ProblemText(text: problem.text()) }
        }
        // What was in the way is gone, so what the row shows can be kept.
        .onChange(of: problem) { _, newProblem in
            if newProblem == nil, !isFocused { saveChanges() }
        }
    }

    private func saveChanges() {
        do {
            try unsaved.save(item, in: modelContext)
        } catch {
            saveProblem = Message.listSaveFailed.text(error.localizedDescription)
        }
    }
}

struct AddNewItemRow: View {
    @Binding var text: String
    let placeholder: LocalizedStringKey
    let problem: Message?
    let onCommit: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack {
            Image(systemName: "plus.circle.fill")
                .foregroundColor(.accentColor)
                .imageScale(.large)

            VStack(alignment: .leading, spacing: 4) {
                TextField(placeholder, text: $text)
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit {
                        onCommit()
                        isFocused = false
                    }
                if let problem { ProblemText(text: problem.text()) }
            }
        }
    }
}

#Preview {
    EditableListManager(title: "Categories", itemType: CATEGORY, placeholder: "Add Category")
        .modelContainer(for: [EditableListItem.self])
}
