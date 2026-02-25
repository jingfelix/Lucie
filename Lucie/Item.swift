//
//  Item.swift
//  Lucie
//
//  Created by jingfelix on 2026/2/25.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
