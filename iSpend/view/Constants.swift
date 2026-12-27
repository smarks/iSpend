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

// What an expense without a category stores, in every language. Screens show
// `ExpenseModel.label(forCategory:)` instead.
let NO_CATEGORY = "None"

// Expense/Budget type constants
let NECESSARY = 1
let DISCRETIONARY = 2