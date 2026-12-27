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
                    EditableListRow(item: item)
                }
                .onDelete(perform: deleteItems)

                if editMode == .inactive {
                    AddNewItemRow(text: $newItemText, placeholder: placeholder) {
                        addItem()
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    EditButton()
                }
            }
            .environment(\.editMode, $editMode)
        }
    }

    private func addItem() {
        let trimmed = newItemText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Prevent duplicates (case-insensitive), also of having no category.
        guard !(itemType == CATEGORY && ExpenseModel.isNoCategory(trimmed)) else {
            newItemText = ""
            return
        }
        addStartingLists()
        do {
            _ = try DataStore.addToList(trimmed, type: itemType, in: modelContext)
            try modelContext.save()
            newItemText = ""
        } catch {
            print("Could not add to the list: \(error)")
        }
    }

    private func deleteItems(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(items[index])
        }
        modelContext.saveNow()
    }
}

struct EditableListRow: View {
    let item: EditableListItem
    @State private var editedText: String
    @FocusState private var isFocused: Bool
    @Environment(\.modelContext) private var modelContext

    init(item: EditableListItem) {
        self.item = item
        self._editedText = State(initialValue: item.text)
    }

    var body: some View {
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
    }

    private func saveChanges() {
        // The item can be gone: deleted by another device, or merged away.
        guard !item.isDeleted, item.modelContext != nil else { return }
        // A category cannot take the name for having none.
        if item.type == CATEGORY, ExpenseModel.isNoCategory(editedText.trimmingCharacters(in: .whitespacesAndNewlines)) {
            editedText = item.text
        }
        if editedText != item.text {
            item.text = editedText
            modelContext.saveNow()
        }
    }
}

struct AddNewItemRow: View {
    @Binding var text: String
    let placeholder: LocalizedStringKey
    let onCommit: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack {
            Image(systemName: "plus.circle.fill")
                .foregroundColor(.accentColor)
                .imageScale(.large)

            TextField(placeholder, text: $text)
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit {
                    onCommit()
                    isFocused = false
                }
        }
    }
}

#Preview {
    EditableListManager(title: "Categories", itemType: CATEGORY, placeholder: "Add Category")
        .modelContainer(for: [EditableListItem.self])
}
