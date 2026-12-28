//
//  LanguageUITests.swift
//  iSpendUITests
//

import XCTest

/// Goes through the main screen, the expense editor and every screen in Settings
/// in French and in Spanish, reads some of their texts, and keeps pictures.
final class LanguageUITests: ISpendUITestCase {
    /// The words the test looks for, in one language.
    private struct Words {
        let language: String
        let region: String
        let amount: String
        let shownAmount: String
        let main: [String]
        let editor, essential, done, cancel, discard: String
        let name, none: String
        let indulgent, sure, dontDoIt, reallySure, keepEditing: String
        let settings, budgets, reports, total, data, copy, copied: String
        let importClipboard, merge, skipped, categories, food, reflections, about, tagline: String
        let missingAmount: String
    }

    private static let french = Words(
        language: "fr", region: "fr_FR", amount: "12,50", shownAmount: "12,50",
        main: ["Vue d’ensemble", "Dépenses nécessaires", "Période\u{A0}:", "Dépensé", "Restant", "Aucun budget", "0 dépense"],
        editor: "Dépense", essential: "Essentiel", done: "Terminé", cancel: "Annuler",
        discard: "Abandonner les modifications",
        name: "Nom", none: "Aucune",
        indulgent: "Petit plaisir", sure: "Voulez-vous vraiment l’enregistrer\u{A0}?",
        dontDoIt: "Renoncez-y", reallySure: "Voulez-vous vraiment, vraiment l’enregistrer\u{A0}?",
        keepEditing: "Continuer la modification",
        settings: "Réglages", budgets: "Budgets",
        reports: "Rapports", total: "Total", data: "Gestion des données", copy: "Copier au format CSV", copied: "Copié",
        importClipboard: "Importer depuis le presse-papiers", merge: "Fusionner",
        skipped: "Dépenses ajoutées\u{A0}: 0\nDéjà présentes\u{A0}: 1",
        categories: "Catégories", food: "Alimentation", reflections: "Réflexions", about: "À propos",
        tagline: "Dépenser de façon réfléchie, plus facilement", missingAmount: "Saisissez un montant."
    )

    private static let spanish = Words(
        language: "es", region: "es_ES", amount: "12,50", shownAmount: "12,50",
        main: ["Resumen", "Gastos necesarios", "Período:", "Gastado", "Restante", "Sin presupuesto", "0 gastos"],
        editor: "Gasto", essential: "Esencial", done: "Listo", cancel: "Cancelar", discard: "Descartar cambios",
        name: "Nombre", none: "Ninguna",
        indulgent: "Capricho", sure: "¿Seguro que quieres guardarlo?",
        dontDoIt: "No lo hagas", reallySure: "¿Seguro, seguro que quieres guardarlo?",
        keepEditing: "Seguir editando",
        settings: "Ajustes", budgets: "Presupuestos",
        reports: "Informes", total: "Total", data: "Gestión de datos", copy: "Copiar como CSV", copied: "Copiado",
        importClipboard: "Importar desde el portapapeles", merge: "Combinar",
        skipped: "Gastos añadidos: 0\nYa estaban aquí: 1",
        categories: "Categorías", food: "Comida", reflections: "Reflexiones", about: "Acerca de",
        tagline: "Gastar con conciencia, más fácil", missingAmount: "Introduce un importe."
    )

    func testFrench() { goThroughScreens(in: Self.french) }

    func testSpanish() { goThroughScreens(in: Self.spanish) }

    private func goThroughScreens(in words: Words) {
        launch(region: words.region, language: words.language)
        words.main.forEach(expectText)
        addExpense(in: words)
        openSettings()
        expectTitle(words.settings)
        keepPicture("settings", words)

        open(words.budgets, title: words.budgets, words) {}
        open(words.reports, title: words.reports, words) { self.expectText(words.total) }
        open(words.categories, title: words.categories, words) {
            XCTAssertTrue(self.app.textFields.matching(NSPredicate(format: "value == %@", words.food)).firstMatch.exists)
        }
        open(words.reflections, title: words.reflections, words) {}
        open(words.about, title: words.about, words) { self.expectText(words.tagline) }
        open(words.data, title: words.data, words) { self.copyAndImport(in: words) }
    }

    private func addExpense(in words: Words) {
        app.navigationBars["iSpend"].buttons.element(boundBy: 0).tap()
        expectTitle(words.editor)
        expectText(words.essential)
        expectText(words.missingAmount)
        XCTAssertTrue(row(containing: words.none).exists, "The category should read \(words.none)")
        let nameField = app.textFields[words.name]
        nameField.tap()
        nameField.typeText("Test")
        let amountField = app.textFields["money-field"]
        amountField.tap()
        amountField.typeText(words.amount)
        keepPicture("editor", words)
        app.navigationBars[words.editor].buttons[words.done].tap()
        let label = expenseRow(named: "Test").label
        XCTAssertTrue(label.contains(words.shownAmount) && label.contains(words.none), label)
        keepPicture("main", words)

        app.navigationBars["iSpend"].buttons.element(boundBy: 0).tap()
        expectTitle(words.editor)
        nameField.tap()
        nameField.typeText("x")
        amountField.tap()
        amountField.typeText(words.amount)
        for (priority, question) in [(words.indulgent, words.sure), (words.dontDoIt, words.reallySure)] {
            app.buttons[priority].tap()
            app.navigationBars[words.editor].buttons[words.done].tap()
            let alert = app.alerts[question]
            XCTAssertTrue(alert.waitForExistence(timeout: 5), "No question \(question)")
            keepPicture(priority, words)
            alert.buttons[words.keepEditing].tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        }
        app.navigationBars[words.editor].buttons[words.cancel].tap()
        let discard = app.buttons[words.discard].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        discard.tap()
        XCTAssertTrue(app.navigationBars[words.editor].waitForNonExistence(timeout: 5))
    }

    private func copyAndImport(in words: Words) {
        app.buttons[words.copy].tap()
        XCTAssertTrue(app.alerts[words.copied].waitForExistence(timeout: 5))
        app.alerts[words.copied].buttons["OK"].tap()
        importFromClipboard(button: words.importClipboard, merge: words.merge)
        keepPicture("import", words)
        app.buttons[words.merge].tap()
        // `firstMatch`, as in `expectText`, does not find the two lines of an alert.
        XCTAssertTrue(app.alerts.staticTexts[words.skipped].waitForExistence(timeout: 5), "No text \(words.skipped)")
        app.alerts.buttons["OK"].tap()
    }

    private func openSettings() {
        app.navigationBars["iSpend"].buttons.element(boundBy: 1).tap()
    }

    /// Opens a screen from Settings, checks it, and goes back.
    private func open(_ item: String, title: String, _ words: Words, check: () -> Void) {
        let button = app.buttons[item].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No \(item)")
        button.tap()
        expectTitle(title)
        keepPicture(title, words)
        check()
        let bar = app.navigationBars[title]
        let done = bar.buttons[words.done]
        (done.exists ? done : bar.buttons[words.cancel]).tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
    }

    private func expectTitle(_ title: String) {
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), "No screen \(title)")
    }

    private func expectText(_ text: String) {
        XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: 5), "No text \(text)")
    }

    private func keepPicture(_ name: String, _ words: Words) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(words.language)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
