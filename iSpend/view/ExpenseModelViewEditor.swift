//
//  ExpenseModelViewEditor.swift
//  iSpend
//
//  Created by Spencer Marks on 8/15/24.
//

import Foundation
import SwiftUI
import SwiftData

struct ExpenseModelViewEditor: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.addStartingLists) private var addStartingLists

    @Query(filter: #Predicate<EditableListItem> { item in item.type == CATEGORY })
    private var categories: [EditableListItem]

    @Query(filter: #Predicate<EditableListItem> { item in item.type == MEDIATION })
    private var mediations: [EditableListItem]

    /// The stored expense being edited, or nil for a new one.
    private let expenseID: PersistentIdentifier?
    /// Done was pressed. A second press must not add a new expense twice.
    @State private var hasSaved = false
    @State private var saveProblem = ""
    @State private var isShowingSaveProblem = false
    @State private var isAskingBeforeSaving = false
    @State private var draft: ExpenseDraft
    @State private var original: ExpenseDraft

    @State private var messageToReflectOn: String = ""

    /// The picker's choice for typing a new category, which is never stored. No
    /// category has this name: typing and importing both refuse one that is blank.
    private static let newCategoryID = "\n"

    /// Flat list of every picker option with guaranteed-unique ids.
    /// "None" comes first and "New Category…" last; saved categories fill the middle.
    private var allCategoryOptions: [(id: String, label: String)] {
        let reserved: Set<String> = [NO_CATEGORY, Self.newCategoryID]
        // Deduplicate and exclude reserved ids so nothing collides.
        var seen = reserved
        var opts: [(id: String, label: String)] = [(NO_CATEGORY, ExpenseModel.label(forCategory: NO_CATEGORY))]
        for name in categories.map(\.text) {
            guard !name.isEmpty, !seen.contains(name) else { continue }
            seen.insert(name)
            opts.append((name, name))
        }
        // Include the expense's current category if it was deleted from Settings.
        let current = draft.category
        if !seen.contains(current) {
            opts.append((current, current))
        }
        opts.append((Self.newCategoryID, String(localized: "New Category…")))
        return opts
    }

    private var categoryPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Category", selection: $selectedCategory) {
                ForEach(allCategoryOptions, id: \.id) { option in
                    Text(option.label).tag(option.id)
                }
            }
            .pickerStyle(MenuPickerStyle())
            .onChange(of: selectedCategory) { _, newValue in
                if newValue == Self.newCategoryID {
                    isAddingNewCategory = true
                    newCategoryText = ""
                } else {
                    isAddingNewCategory = false
                    draft.category = newValue
                }
            }

            if isAddingNewCategory {
                TextField("Type new category name", text: $newCategoryText)
                    .submitLabel(.done)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .focused($isNewCategoryFocused)
                    .onSubmit { finaliseNewCategory() }
                    .onAppear { isNewCategoryFocused = true }
            }
        }
    }

    /// Returns whether nothing went wrong. If something did, the field stays.
    @discardableResult
    private func finaliseNewCategory() -> Bool {
        let trimmed = newCategoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        if ExpenseModel.isNoCategory(trimmed) {
            draft.category = NO_CATEGORY
            selectedCategory = NO_CATEGORY
        } else {
            addStartingLists()
            var category = trimmed
            do {
                // An equal category is used again, whatever its capitals.
                // Saved immediately so @Query picks it up and the Picker tag exists.
                try DataStore.allOrNothing(in: modelContext) {
                    category = try DataStore.addToList(trimmed, type: CATEGORY, in: modelContext)
                }
            } catch {
                saveProblem = Message.listSaveFailed.text(error.localizedDescription)
                isShowingSaveProblem = true
                return false
            }
            draft.category = category
            selectedCategory = category
        }
        isAddingNewCategory = false
        return true
    }

    private var datePicker: some View {
        DatePicker("Date", selection: $draft.date, in: ...Date())
    }

    init(target: ExpenseEditorTarget) {
        let draft: ExpenseDraft
        switch target {
        case .new(let type):
            expenseID = nil
            draft = ExpenseDraft(ExpenseModel(type: type))
        case .existing(let id, let stored):
            expenseID = id
            draft = stored
        }
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
        _selectedCategory = State(initialValue: draft.category)
    }

    private var hasChanges: Bool {
        draft != original || (isAddingNewCategory && !newCategoryText.isEmpty)
    }

    private var typeColor: Color {
        // Must stay in sync with ExpenseModelView.priorityColor
        colorForLevel(draft.priority)
    }

    private func colorForLevel(_ level: Int) -> Color {
        switch level {
        case 1:     return .green
        case 2:     return Color(red: 0.6, green: 0.8, blue: 0.2)   // lime
        case 3:     return .yellow
        case 4:     return .orange
        case 5:     return Color(red: 0.95, green: 0.5, blue: 0.2)  // dark orange
        case 6:     return Color(red: 0.95, green: 0.35, blue: 0.3) // warm red
        default:    return .red
        }
    }

    private func priorityLabel(_ level: Int) -> LocalizedStringKey {
        switch level {
        case 1: return "Essential"
        case 2: return "Important"
        case 3: return "Necessary"
        case 4: return "Could Skip"
        case 5: return "Discretionary"
        case ExpenseDraft.indulgent: return "Indulgent"
        case ExpenseDraft.dontDoIt: return "Don't Do It"
        default: return "–"
        }
    }

    private var reflectionSection: some View {
        Section {
            Text(messageToReflectOn)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .italic()
                .accessibilityIdentifier("reflection")
        } header: {
            Text("Reflection")
        }
    }

    @State private var selectedCategory: String
    @State private var isAddingNewCategory = false
    @State private var newCategoryText = ""

    @FocusState private var isFocused: Bool
    @FocusState private var isNewCategoryFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    Text("Description:")
                    TextField("Name", text: $draft.name)
                        .focused($isFocused)
                        .submitLabel(.done)
                        .onChange(of: isFocused) {
                            // Only a new expense: a saved one keeps the name it has.
                            if !isFocused && expenseID == nil { draft.takeAmountFromName() }
                        }
                }

                MoneyField(label: "Amount:", entry: $draft.amount)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Priority:")
                        Spacer()
                        Text(priorityLabel(draft.priority))
                            .fontWeight(.semibold)
                            .foregroundColor(typeColor)
                            .contentTransition(.numericText())
                            .animation(.easeInOut(duration: 0.15), value: draft.priority)
                    }

                    HStack(spacing: 0) {
                        ForEach(ExpenseDraft.priorities, id: \.self) { level in
                            Button {
                                draft.setPriority(level)
                                UIImpactFeedbackGenerator(style: level > 3 ? .medium : .light).impactOccurred()
                            } label: {
                                Circle()
                                    .fill(colorForLevel(level))
                                    .frame(width: 30, height: 30)
                                    .overlay {
                                        if draft.priority == level {
                                            Circle()
                                                .strokeBorder(.white, lineWidth: 3)
                                                .shadow(radius: 2)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(priorityLabel(level)))
                            .accessibilityAddTraits(draft.priority == level ? .isSelected : [])
                            .frame(maxWidth: .infinity)
                        }
                    }

                    HStack {
                        Text("Essential")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("Luxury")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                reflectionSection

                TextField("Notes", text: $draft.note)
                    .submitLabel(.done)

                datePicker

                categoryPicker
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                if messageToReflectOn.isEmpty {
                    messageToReflectOn = mediations.randomElement()?.text ?? Reflections.first
                }
            }
            .onChange(of: ReflectionGroup(priority: draft.priority)) { _, group in
                messageToReflectOn = Reflections.pick(
                    for: group, from: mediations.map(\.text), insteadOf: messageToReflectOn
                )
            }
            .navigationTitle("Expense Editor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        if questionBeforeSaving == nil { saveActivity() } else { isAskingBeforeSaving = true }
                    }
                    .disabled(!draft.canSave || hasSaved)
                }
                ToolbarItem(placement: .topBarLeading) {
                    CancelEditingButton(hasChanges: hasChanges) { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .alert("Error", isPresented: $isShowingSaveProblem) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveProblem)
        }
        .alert(Text(questionBeforeSaving ?? ""), isPresented: $isAskingBeforeSaving) {
            Button("Save") { saveActivity() }
            Button("Keep Editing", role: .cancel) {}
        }
    }

    private var questionBeforeSaving: LocalizedStringResource? {
        draft.questionBeforeSaving(original: original)
    }

    /// Closes the editor only once the expense is stored.
    private func saveActivity() {
        guard draft.canSave, !hasSaved else { return }
        if isAddingNewCategory, !finaliseNewCategory() { return }
        hasSaved = true
        do {
            try DataStore.save(draft, original: original, expenseID: expenseID, in: modelContext)
            dismiss()
        } catch {
            hasSaved = false
            saveProblem = Message.saveFailed.text(error.localizedDescription)
            isShowingSaveProblem = true
        }
    }
}
