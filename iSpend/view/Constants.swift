//
//  Constants.swift
//  iSpend
//
//  Created by Spencer Marks on 9/17/25.
//

import Foundation

// Item type constants
let UNDEFINED = 0
let CATEGORY = 1
let MEDIATION = 2
/// Not in a list itself: says that a person once emptied the list whose type is
/// its text, so an empty one is no longer a new one. It stays when a person adds
/// to the list again, and a reset removes it. Stored with the lists, so that it reaches the other devices and
/// goes when they do, as when somebody signs out of iCloud.
let EMPTIED_LIST = 3

// What an expense without a category stores, in every language. Screens show
// `ExpenseModel.label(forCategory:)` instead.
let NO_CATEGORY = "None"

// Expense/Budget type constants
let NECESSARY = 1
let DISCRETIONARY = 2