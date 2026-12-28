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
    /// What was typed in the rows and is not stored yet.
    @State private var unsaved: [PersistentIdentifier: String] = [:]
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

    private var hasUnsavedText: Bool { !unsavedItems.isEmpty || !newItemText.isEmpty }

    private var unsavedItems: [EditableListItem] {
        items.filter { item in unsaved[item.persistentModelID].map { $0 != item.text } ?? false }
    }

    /// Saves what is still being typed first: once this screen has gone, nothing
    /// can say that it failed. A text that is refused is let go, since the
    /// reason stands under it.
    private func finish() {
        for item in unsavedItems {
            guard let text = unsaved[item.persistentModelID] else { continue }
            do {
                try DataStore.rename(item, to: text.trimmingCharacters(in: .whitespacesAndNewlines), in: modelContext)
            } catch {
                saveProblem = Message.listSaveFailed.text(error.localizedDescription)
                return
            }
        }
        addItem()
        if saveProblem == nil { dismiss() }
    }

    private func discard() {
        // The row being typed in saves only what is in here.
        unsaved = [:]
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
            try DataStore.delete(offsets.map { items[$0] }, in: modelContext)
        } catch {
            saveProblem = Message.deleteFailed.text(error.localizedDescription)
        }
    }
}

struct EditableListRow: View {
    let item: EditableListItem
    /// The other texts in the list.
    let others: [String]
    @Binding var saveProblem: String?
    @Binding var unsaved: [PersistentIdentifier: String]
    @State private var editedText: String
    @FocusState private var isFocused: Bool
    @Environment(\.modelContext) private var modelContext

    init(
        item: EditableListItem, others: [String], saveProblem: Binding<String?>,
        unsaved: Binding<[PersistentIdentifier: String]>
    ) {
        self.item = item
        self.others = others
        _saveProblem = saveProblem
        _unsaved = unsaved
        _editedText = State(initialValue: item.text)
    }

    /// Stays, with the text as typed, until it is put right. The stored text is
    /// kept meanwhile.
    private var problem: Message? {
        guard isItemStored, editedText != item.text else { return nil }
        return DataStore.problem(withListText: editedText, type: item.type, beside: others)
    }

    /// The item can be gone: deleted by another device, or merged away.
    private var isItemStored: Bool {
        !item.isDeleted && item.modelContext != nil
    }

    private var storedText: String? { isItemStored ? item.text : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Item", text: $editedText)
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
        .onChange(of: editedText) { unsaved[item.persistentModelID] = editedText }
        .onChange(of: storedText) { oldText, newText in
            editedText = Self.text(typed: editedText, before: oldText, after: newText)
        }
        // What was in the way is gone, so what the row shows can be kept.
        .onChange(of: problem) { _, newProblem in
            if newProblem == nil, !isFocused { saveChanges() }
        }
    }

    /// What the row shows once the stored text changes, as when another device
    /// renames it. The old text must not be saved over that, but what someone
    /// typed here stays.
    static func text(typed: String, before: String?, after: String?) -> String {
        guard let after, typed == before else { return typed }
        return after
    }

    private func saveChanges() {
        guard isItemStored, unsaved[item.persistentModelID] != nil, editedText != item.text, problem == nil else { return }
        let text = editedText.trimmingCharacters(in: .whitespacesAndNewlines)
        // Also when only spaces were added, which are not kept.
        guard text != item.text else { return editedText = item.text }
        do {
            if try DataStore.rename(item, to: text, in: modelContext) {
                editedText = text
                unsaved[item.persistentModelID] = nil
            }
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
