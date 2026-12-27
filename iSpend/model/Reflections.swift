//
//  Reflections.swift
//  iSpend
//

import Foundation

/// How hard a reflection presses, matched to the priority of the expense.
enum ReflectionGroup: CaseIterable {
    case light, questioning, pointed

    init(priority: Int) {
        switch priority {
        case ...3: self = .light
        case 4...5: self = .questioning
        default: self = .pointed
        }
    }
}

/// The reflections a new install starts with, and the choice of which to show.
enum Reflections {
    /// Also what the editor shows when there are no reflections.
    static let first = String(localized: "Take a moment to reflect on this purchase.")

    static let builtIn: [(text: String, group: ReflectionGroup)] = [
        (first, .light),
        (String(localized: "Will this bring lasting value?"), .light),
        (String(localized: "Is this aligned with your goals?"), .light),
        (String(localized: "How will you feel about this tomorrow?"), .light),
        (String(localized: "Is this a need or a want?"), .questioning),
        (String(localized: "Would you still want this in a week?"), .questioning),
        (String(localized: "Do you already have something like this?"), .questioning),
        (String(localized: "Would you buy it at full price?"), .questioning),
        (String(localized: "What are you feeling right now?"), .pointed),
        (String(localized: "What else could you do with this money?"), .pointed),
        (String(localized: "What would happen if you went without it?"), .pointed),
        (String(localized: "How many hours of work does this cost?"), .pointed)
    ]

    /// How often a choice comes from the matching group instead of the whole list.
    static let matchingShare = 0.75

    /// The reflections in `texts` for `group`. Only the text is stored, so one that
    /// is not built in, or was edited, belongs to every group.
    static func matching(_ group: ReflectionGroup, in texts: [String]) -> [String] {
        texts.filter { text in
            guard let known = builtIn.first(where: { $0.text == text }) else { return true }
            return known.group == group
        }
    }

    /// Picks a reflection for `group`, and not the one already `shown` unless it is
    /// the only one there is.
    static func pick(
        for group: ReflectionGroup,
        from texts: [String],
        insteadOf shown: String,
        using generator: inout some RandomNumberGenerator
    ) -> String {
        let others = texts.filter { $0 != shown }
        let matches = matching(group, in: others)
        let isMatching = Double.random(in: 0..<1, using: &generator) < matchingShare
        let choices = isMatching && !matches.isEmpty ? matches : others
        return choices.randomElement(using: &generator) ?? texts.first ?? first
    }
}
