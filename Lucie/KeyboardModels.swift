//
//  KeyboardModels.swift
//  Lucie
//
//  Created by Codex on 2026/2/26.
//

import Foundation
import SwiftData

@Model
final class KeystrokeSession {
    @Attribute(.unique) var id: UUID
    var startedAt: Date
    var endedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \KeystrokeEvent.session)
    var events: [KeystrokeEvent]

    init(
        id: UUID = UUID(),
        startedAt: Date,
        endedAt: Date,
        events: [KeystrokeEvent] = []
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.events = events
    }

    var eventCount: Int {
        events.count
    }

    var duration: TimeInterval {
        endedAt.timeIntervalSince(startedAt)
    }
}

@Model
final class KeystrokeEvent {
    @Attribute(.unique) var id: UUID
    var timestamp: Date
    var displayText: String
    var rawCharacters: String
    var keyCode: Int
    var modifierFlagsRawValue: Int
    var eventType: String
    var source: String
    var session: KeystrokeSession?

    init(
        id: UUID = UUID(),
        timestamp: Date,
        displayText: String,
        rawCharacters: String,
        keyCode: Int,
        modifierFlagsRawValue: Int,
        eventType: String,
        source: String,
        session: KeystrokeSession? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.displayText = displayText
        self.rawCharacters = rawCharacters
        self.keyCode = keyCode
        self.modifierFlagsRawValue = modifierFlagsRawValue
        self.eventType = eventType
        self.source = source
        self.session = session
    }
}

@Model
final class RecorderSettings {
    @Attribute(.unique) var id: UUID
    var isRecordingEnabled: Bool
    var isModifierRecordingEnabled: Bool?
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        isRecordingEnabled: Bool = true,
        isModifierRecordingEnabled: Bool? = true,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.isRecordingEnabled = isRecordingEnabled
        self.isModifierRecordingEnabled = isModifierRecordingEnabled
        self.updatedAt = updatedAt
    }
}
