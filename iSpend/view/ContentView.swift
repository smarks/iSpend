//
//  ContentView.swift
//
//
//  Created by Spencer Marks on 5/7/24.
//

import SwiftData
import SwiftUI

enum SortField {
    case date, name, category, amount
}

struct SortState {
    var field: SortField = .date
    var ascending: Bool = false  // default: newest first
}

/// What the expense editor is open on. It holds a copy, not the stored expense,
/// which another device can delete while the editor is open.
enum ExpenseEditorTarget: Identifiable {
    case new(type: Int)
    case existing(id: PersistentIdentifier, draft: ExpenseDraft)

    var id: PersistentIdentifier? {
        switch self {
        case .new: return nil
        case .existing(let id, _): return id
        }
    }
}

/// Which budget is being edited. Not the stored budget itself: when iCloud
/// delivers another copy meanwhile, that one can be the copy that stays.
private struct BudgetToEdit: Identifiable {
    let type: Int
    var id: Int { type }
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    private let problems: AppProblems
    /// What went wrong in this window.
    @State private var windowProblem: String?

    init(problems: AppProblems) {
        self.problems = problems
    }

    private var nextProblem: Binding<String?> {
        Binding {
            windowProblem ?? problems.texts.first
        } set: { _ in
            if windowProblem != nil { windowProblem = nil } else { problems.dismissFirst() }
        }
    }

    @Query(filter: #Predicate<ExpenseModel> { expense in expense.typeMap == NECESSARY }, sort: [SortDescriptor(\ExpenseModel.date)])
    private var necessaryExpenses: [ExpenseModel]

    @Query(filter: #Predicate<ExpenseModel> { expense in expense.typeMap == DISCRETIONARY }, sort: [SortDescriptor(\ExpenseModel.date)])
    private var discretionaryExpenses: [ExpenseModel]

    @Query(filter: #Predicate<BudgetModel> { budget in budget.type == NECESSARY })
    private var necessaryBudgets: [BudgetModel]

    @Query(filter: #Predicate<BudgetModel> { budget in budget.type == DISCRETIONARY })
    private var discretionaryBudgets: [BudgetModel]

    // Nil only for the moment before `addMissingBudgets` puts one back. An
    // unsaved stand-in must never be shown: edits to it would be lost.
    private var necessaryBudget: BudgetModel? { necessaryBudgets.kept }
    private var discretionaryBudget: BudgetModel? { discretionaryBudgets.kept }

    private var isBudgetMissing: Bool {
        necessaryBudgets.isEmpty || discretionaryBudgets.isEmpty
    }

    private func inPeriod(_ expenses: [ExpenseModel], of budget: BudgetModel?) -> [ExpenseModel] {
        guard let budget else { return expenses }
        let start = budget.currentPeriodStart
        let end = budget.currentPeriodEnd
        return expenses.filter { $0.date >= start && $0.date < end }
    }

    private var necessaryExpensesInPeriod: [ExpenseModel] {
        inPeriod(necessaryExpenses, of: necessaryBudget)
    }

    private var discretionaryExpensesInPeriod: [ExpenseModel] {
        inPeriod(discretionaryExpenses, of: discretionaryBudget)
    }

    private var necessaryPeriodIDs: Set<PersistentIdentifier> {
        Set(necessaryExpensesInPeriod.map(\.persistentModelID))
    }

    private var discretionaryPeriodIDs: Set<PersistentIdentifier> {
        Set(discretionaryExpensesInPeriod.map(\.persistentModelID))
    }

    @State private var editorTarget: ExpenseEditorTarget?
    @State private var showingSettings: Bool = false
    @State private var budgetToEdit: BudgetToEdit?
    /// True until a sheet has gone from the screen, which takes longer than
    /// the values above.
    @State private var isCovered = false

    private var hasSheet: Bool { editorTarget != nil || showingSettings || budgetToEdit != nil }
    @State private var necessarySort = SortState()
    @State private var discretionarySort = SortState()

    private func sorted(_ expenses: [ExpenseModel], by state: SortState) -> [ExpenseModel] {
        switch state.field {
        case .date:     return expenses.sorted { state.ascending ? $0.date < $1.date : $0.date > $1.date }
        case .name:     return expenses.sorted { state.ascending ? $0.name.localizedCompare($1.name) == .orderedAscending : $0.name.localizedCompare($1.name) == .orderedDescending }
        case .category: return expenses.sorted { state.ascending ? $0.categoryLabel.localizedCompare($1.categoryLabel) == .orderedAscending : $0.categoryLabel.localizedCompare($1.categoryLabel) == .orderedDescending }
        case .amount:   return expenses.sorted { state.ascending ? $0.amount < $1.amount : $0.amount > $1.amount }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(header: sectionHeader("Overview")) {
                    OverviewView(
                        necessaryExpenses: necessaryExpenses,
                        discretionaryExpenses: discretionaryExpenses,
                        necessaryExpensesInPeriod: necessaryExpensesInPeriod,
                        discretionaryExpensesInPeriod: discretionaryExpensesInPeriod
                    )
                }

                Section(header: sectionHeader("Necessary Expenses", type: NECESSARY)) {
                    if let necessaryBudget {
                        summary(of: necessaryExpensesInPeriod, budget: necessaryBudget)
                    }
                    Heading(sortState: $necessarySort)
                    if necessaryExpenses.isEmpty {
                        Text("No expenses yet")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(sorted(necessaryExpenses, by: necessarySort), id: \.persistentModelID) { item in
                            Button {
                                editorTarget = .existing(id: item.persistentModelID, draft: ExpenseDraft(item))
                            } label: {
                                ExpenseModelView(
                                    expenseModel: item,
                                    isInPeriod: necessaryPeriodIDs.contains(item.persistentModelID)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens the expense for editing")
                        }.onDelete { offsets in delete(from: sorted(necessaryExpenses, by: necessarySort), at: offsets) }
                    }
                }

                Section(header: sectionHeader("Discretionary Expenses", type: DISCRETIONARY)) {
                    if let discretionaryBudget {
                        summary(of: discretionaryExpensesInPeriod, budget: discretionaryBudget)
                    }
                    Heading(sortState: $discretionarySort)
                    if discretionaryExpenses.isEmpty {
                        Text("No expenses yet")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(sorted(discretionaryExpenses, by: discretionarySort), id: \.persistentModelID) { item in
                            Button {
                                editorTarget = .existing(id: item.persistentModelID, draft: ExpenseDraft(item))
                            } label: {
                                ExpenseModelView(
                                    expenseModel: item,
                                    isInPeriod: discretionaryPeriodIDs.contains(item.persistentModelID)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens the expense for editing")
                        }.onDelete { offsets in delete(from: sorted(discretionaryExpenses, by: discretionarySort), at: offsets) }
                    }
                }
            }
            .navigationTitle("iSpend")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        editorTarget = .new(type: NECESSARY)
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gear")
                    }
                }
            }
            .onChange(of: isBudgetMissing, initial: true) { _, isMissing in
                guard isMissing else { return }
                do {
                    try DataStore.addMissingBudgets(in: modelContext)
                } catch {
                    problems.report(.startingDataFailed, error.localizedDescription)
                }
            }
            .alert(problem: nextProblem, canShow: !hasSheet && !isCovered)
            .onChange(of: hasSheet) { if hasSheet { isCovered = true } }
            .sheet(item: $budgetToEdit, onDismiss: uncover) { target in
                if let budget = target.type == NECESSARY ? necessaryBudget : discretionaryBudget {
                    BudgetAmountEditor(budget: budget)
                }
            }
            .sheet(item: $editorTarget, onDismiss: uncover) { target in
                ExpenseModelViewEditor(target: target)
                    .environment(\.modelContext, modelContext)
            }
            .sheet(isPresented: $showingSettings, onDismiss: uncover) {
                SettingsView()
                    .environment(\.modelContext, modelContext)
            }
        }
    }

    private func uncover() { isCovered = hasSheet }

    private func summary(of expenses: [ExpenseModel], budget: BudgetModel) -> some View {
        SummaryView(expenses: expenses, budget: budget, problem: $windowProblem) { budgetToEdit = BudgetToEdit(type: budget.type) }
    }

    /// With a + for a new expense, if the section holds expenses of one `type`.
    private func sectionHeader(_ title: LocalizedStringKey, type: Int? = nil) -> some View {
        HStack {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
                .textCase(nil)
            Spacer()
            if let type {
                Button {
                    editorTarget = .new(type: type)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption)
                        .fontWeight(.bold)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
            }
        }
    }

    private func delete(from expenses: [ExpenseModel], at offsets: IndexSet) {
        do {
            try DataStore.delete(offsets.map { expenses[$0] }, in: modelContext)
        } catch {
            windowProblem = Message.deleteFailed.text(error.localizedDescription)
        }
    }
}

struct Heading: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Binding var sortState: SortState

    var body: some View {
        HStack {
            // Room for the row's dot and arrow, so the columns line up.
            Color.clear.frame(width: ExpenseModelView.dotWidth, height: 1)
            if ExpenseModelView.isStacked(dynamicTypeSize, horizontalSizeClass) {
                Grid(alignment: .leading, verticalSpacing: 8) {
                    GridRow { dateAndName }
                    GridRow { categoryAndAmount }
                }
            } else {
                dateAndName
                categoryAndAmount
            }
            ExpenseModelView.chevron.hidden()
        }
    }

    @ViewBuilder
    private var dateAndName: some View {
        columnHeader("Date", field: .date)
        columnHeader("Name", field: .name)
    }

    @ViewBuilder
    private var categoryAndAmount: some View {
        columnHeader("Category", field: .category)
        columnHeader("Amount", field: .amount)
    }

    private func columnHeader(_ title: LocalizedStringKey, field: SortField) -> some View {
        Button {
            if sortState.field == field {
                sortState.ascending.toggle()
            } else {
                sortState = SortState(field: field, ascending: field == .amount ? false : true)
            }
        } label: {
            HStack(spacing: 2) {
                Text(title)
                    .fontWeight(.semibold)
                    .font(.subheadline)
                    .oneLine(smallestScale: 0.4)
                if sortState.field == field {
                    Image(systemName: sortState.ascending ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .fontWeight(.bold)
                }
            }
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
