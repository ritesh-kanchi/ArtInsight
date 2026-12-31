//
//  LogItem.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 1/20/25.
//

import Foundation

struct LogItem {
    var id: String?
    var name: String
    var parameters: [String: String] = [:]
    var date = Date()
}
