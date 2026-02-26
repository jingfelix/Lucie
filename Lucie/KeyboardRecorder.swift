//
//  KeyboardRecorder.swift
//  Lucie
//
//  Created by Codex on 2026/2/26.
//

import AppKit
import ApplicationServices
import Combine
import Foundation
import SwiftData

@MainActor
final class KeyboardRecorder: ObservableObject {
    private struct ModifierKeyToken: Hashable {
        let source: String
        let keyCode: UInt16
    }

    @Published private(set) var isRecordingEnabled: Bool
    @Published private(set) var isModifierRecordingEnabled: Bool
    @Published private(set) var isMonitoring = false
    @Published private(set) var accessibilityGranted = AXIsProcessTrusted()
    @Published private(set) var inputMonitoringGranted = CGPreflightListenEventAccess()

    private let modelContext: ModelContext
    private let splitInterval: TimeInterval = 5 * 60
    private let appProcessID = Int64(ProcessInfo.processInfo.processIdentifier)

    private var settings: RecorderSettings
    private var localMonitor: Any?
    private var globalEventTap: CFMachPort?
    private var globalEventTapSource: CFRunLoopSource?
    private var idleTimer: Timer?
    private var activeModifierPresses: Set<ModifierKeyToken> = []
    private var currentSession: KeystrokeSession?
    private var lastInputAt: Date?

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        let loadedSettings = KeyboardRecorder.loadOrCreateSettings(in: modelContext)
        settings = loadedSettings
        isRecordingEnabled = loadedSettings.isRecordingEnabled
        isModifierRecordingEnabled = loadedSettings.isModifierRecordingEnabled ?? true
        if loadedSettings.isModifierRecordingEnabled == nil {
            loadedSettings.isModifierRecordingEnabled = true
            loadedSettings.updatedAt = Date()
            persistContext()
        }
        updateMonitoringState()
    }

    deinit {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        if let globalEventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), globalEventTapSource, .commonModes)
        }
        if let globalEventTap {
            CFMachPortInvalidate(globalEventTap)
        }
        idleTimer?.invalidate()
    }

    func setRecordingEnabled(_ enabled: Bool) {
        guard enabled != isRecordingEnabled else {
            return
        }

        isRecordingEnabled = enabled
        settings.isRecordingEnabled = enabled
        settings.updatedAt = Date()
        persistContext()
        updateMonitoringState()
    }

    func setModifierRecordingEnabled(_ enabled: Bool) {
        guard enabled != isModifierRecordingEnabled else {
            return
        }

        isModifierRecordingEnabled = enabled
        settings.isModifierRecordingEnabled = enabled
        settings.updatedAt = Date()
        if !enabled {
            activeModifierPresses.removeAll()
        }
        persistContext()
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        refreshPermissionStatus()
    }

    func refreshAccessibilityStatus() {
        refreshPermissionStatus()
    }

    func requestInputMonitoringPermission() {
        _ = CGRequestListenEventAccess()
        refreshPermissionStatus()
    }

    func openInputMonitoringSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
        ) else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func openPrivacySettings() {
        openAccessibilitySettings()
    }

    private func refreshPermissionStatus() {
        accessibilityGranted = AXIsProcessTrusted()
        inputMonitoringGranted = CGPreflightListenEventAccess()
    }

    private func updateMonitoringState() {
        refreshPermissionStatus()
        if isRecordingEnabled {
            startMonitoring()
        } else {
            stopMonitoring()
        }
    }

    private func startMonitoring() {
        guard !isMonitoring else {
            return
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            self?.capture(event, source: "local")
            return event
        }

        installGlobalEventTap()

        let timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            guard let self else {
                return
            }
            Task { @MainActor in
                self.closeSessionIfIdle()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        idleTimer = timer
        isMonitoring = true
    }

    private func stopMonitoring() {
        removeLocalMonitor()
        removeGlobalEventTap()
        activeModifierPresses.removeAll()
        idleTimer?.invalidate()
        idleTimer = nil
        closeCurrentSession(using: lastInputAt)
        lastInputAt = nil
        isMonitoring = false
        persistContext()
    }

    private func installGlobalEventTap() {
        removeGlobalEventTap()

        let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.flagsChanged.rawValue)
        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: KeyboardRecorder.eventTapCallback,
            userInfo: userInfo
        ) else {
            refreshPermissionStatus()
            return
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            refreshPermissionStatus()
            return
        }

        globalEventTap = tap
        globalEventTapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        refreshPermissionStatus()
    }

    private func removeLocalMonitor() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    private func removeGlobalEventTap() {
        if let globalEventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), globalEventTapSource, .commonModes)
            self.globalEventTapSource = nil
        }
        if let globalEventTap {
            CFMachPortInvalidate(globalEventTap)
            self.globalEventTap = nil
        }
    }

    private func handleGlobalEventTap(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let globalEventTap {
                CGEvent.tapEnable(tap: globalEventTap, enable: true)
            }
            return
        }

        guard type == .keyDown || type == .flagsChanged else {
            return
        }

        if event.getIntegerValueField(.eventTargetUnixProcessID) == appProcessID {
            return
        }

        guard let nsEvent = NSEvent(cgEvent: event) else {
            return
        }
        capture(nsEvent, source: "global")
    }

    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }
        let recorder = Unmanaged<KeyboardRecorder>.fromOpaque(userInfo).takeUnretainedValue()
        MainActor.assumeIsolated {
            recorder.handleGlobalEventTap(type: type, event: event)
        }
        return Unmanaged.passUnretained(event)
    }

    private func capture(_ event: NSEvent, source: String) {
        guard isRecordingEnabled else {
            return
        }
        guard event.type == .keyDown || event.type == .flagsChanged else {
            return
        }
        if event.type == .flagsChanged, !isModifierRecordingEnabled {
            return
        }

        let now = Date()
        splitSessionIfNeeded(referenceTime: now)

        if event.type == .flagsChanged,
           handleModifierFlagsChanged(event, source: source, timestamp: now) {
            return
        }

        let session = activeSession(at: now)
        let formatted = KeyEventFormatter.format(event)
        let entry = KeystrokeEvent(
            timestamp: now,
            displayText: formatted.display,
            rawCharacters: formatted.rawCharacters,
            keyCode: Int(event.keyCode),
            modifierFlagsRawValue: Int(event.modifierFlags.rawValue),
            eventType: formatted.eventType,
            source: source,
            session: session
        )
        modelContext.insert(entry)

        session.endedAt = now
        lastInputAt = now
        persistContext()
    }

    private func handleModifierFlagsChanged(_ event: NSEvent, source: String, timestamp: Date) -> Bool {
        guard let transition = KeyEventFormatter.modifierTransition(event) else {
            return false
        }

        let token = ModifierKeyToken(source: source, keyCode: event.keyCode)
        if transition.isDown {
            activeModifierPresses.insert(token)
            return true
        }

        guard activeModifierPresses.remove(token) != nil else {
            return true
        }

        let session = activeSession(at: timestamp)
        let entry = KeystrokeEvent(
            timestamp: timestamp,
            displayText: transition.name,
            rawCharacters: "",
            keyCode: Int(event.keyCode),
            modifierFlagsRawValue: Int(event.modifierFlags.rawValue),
            eventType: "modifierPress",
            source: source,
            session: session
        )
        modelContext.insert(entry)

        session.endedAt = timestamp
        lastInputAt = timestamp
        persistContext()
        return true
    }

    private func splitSessionIfNeeded(referenceTime: Date) {
        guard let lastInputAt else {
            return
        }

        guard referenceTime.timeIntervalSince(lastInputAt) >= splitInterval else {
            return
        }

        closeCurrentSession(using: lastInputAt)
    }

    private func closeSessionIfIdle() {
        guard let lastInputAt else {
            return
        }

        guard Date().timeIntervalSince(lastInputAt) >= splitInterval else {
            return
        }

        closeCurrentSession(using: lastInputAt)
        persistContext()
    }

    private func activeSession(at timestamp: Date) -> KeystrokeSession {
        if let currentSession {
            return currentSession
        }

        let session = KeystrokeSession(startedAt: timestamp, endedAt: timestamp)
        modelContext.insert(session)
        currentSession = session
        return session
    }

    private func closeCurrentSession(using timestamp: Date?) {
        guard let currentSession else {
            return
        }
        if let timestamp {
            currentSession.endedAt = timestamp
        }
        self.currentSession = nil
    }

    private func persistContext() {
        do {
            try modelContext.save()
        } catch {
            assertionFailure("Failed to save model context: \(error)")
        }
    }

    private static func loadOrCreateSettings(in modelContext: ModelContext) -> RecorderSettings {
        var descriptor = FetchDescriptor<RecorderSettings>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        if let settings = try? modelContext.fetch(descriptor).first {
            return settings
        }

        let settings = RecorderSettings()
        modelContext.insert(settings)
        try? modelContext.save()
        return settings
    }
}

private enum KeyEventFormatter {
    private struct ModifierKeyInfo {
        let name: String
        let flag: NSEvent.ModifierFlags
    }

    private static let modifierKeyMap: [UInt16: ModifierKeyInfo] = [
        54: ModifierKeyInfo(name: "Right Command", flag: .command),
        55: ModifierKeyInfo(name: "Command", flag: .command),
        56: ModifierKeyInfo(name: "Shift", flag: .shift),
        57: ModifierKeyInfo(name: "Caps Lock", flag: .capsLock),
        58: ModifierKeyInfo(name: "Option", flag: .option),
        59: ModifierKeyInfo(name: "Control", flag: .control),
        60: ModifierKeyInfo(name: "Right Shift", flag: .shift),
        61: ModifierKeyInfo(name: "Right Option", flag: .option),
        62: ModifierKeyInfo(name: "Right Control", flag: .control),
        63: ModifierKeyInfo(name: "Function", flag: .function)
    ]

    private static let specialKeyMap: [UInt16: String] = [
        36: "Return",
        48: "Tab",
        49: "Space",
        51: "Delete",
        53: "Escape",
        71: "Clear",
        76: "Enter",
        96: "F5",
        97: "F6",
        98: "F7",
        99: "F3",
        100: "F8",
        101: "F9",
        103: "F11",
        105: "F13",
        106: "F16",
        107: "F14",
        109: "F10",
        111: "F12",
        113: "F15",
        114: "Help",
        115: "Home",
        116: "Page Up",
        117: "Forward Delete",
        118: "F4",
        119: "End",
        120: "F2",
        121: "Page Down",
        122: "F1",
        123: "Left Arrow",
        124: "Right Arrow",
        125: "Down Arrow",
        126: "Up Arrow"
    ]

    static func format(_ event: NSEvent) -> (display: String, rawCharacters: String, eventType: String) {
        switch event.type {
        case .flagsChanged:
            let modifier = formatModifierState(event)
            return (modifier, "", "flagsChanged")
        case .keyDown:
            let keyName = formatKeyName(event)
            let prefix = formatModifierPrefix(event.modifierFlags)
            let text = prefix.isEmpty ? keyName : "\(prefix)+\(keyName)"
            return (text, event.characters ?? "", "keyDown")
        default:
            return ("Unknown", event.characters ?? "", "unknown")
        }
    }

    static func modifierTransition(_ event: NSEvent) -> (name: String, isDown: Bool)? {
        guard let info = modifierKeyMap[event.keyCode], info.flag != .capsLock else {
            return nil
        }
        let isDown = event.modifierFlags.contains(info.flag)
        return (info.name, isDown)
    }

    private static func formatModifierState(_ event: NSEvent) -> String {
        guard let info = modifierKeyMap[event.keyCode] else {
            return "Modifier keyCode \(event.keyCode)"
        }
        let state = event.modifierFlags.contains(info.flag) ? "down" : "up"
        return "\(info.name) \(state)"
    }

    private static func formatKeyName(_ event: NSEvent) -> String {
        if let mapped = specialKeyMap[event.keyCode] {
            return mapped
        }

        if let text = event.charactersIgnoringModifiers, !text.isEmpty {
            switch text {
            case "\r":
                return "Return"
            case "\t":
                return "Tab"
            case " ":
                return "Space"
            case "\u{1B}":
                return "Escape"
            case "\u{7F}":
                return "Delete"
            default:
                return text.uppercased()
            }
        }

        return "KeyCode \(event.keyCode)"
    }

    private static func formatModifierPrefix(_ flags: NSEvent.ModifierFlags) -> String {
        var components: [String] = []
        if flags.contains(.command) {
            components.append("Command")
        }
        if flags.contains(.shift) {
            components.append("Shift")
        }
        if flags.contains(.option) {
            components.append("Option")
        }
        if flags.contains(.control) {
            components.append("Control")
        }
        if flags.contains(.function) {
            components.append("Fn")
        }
        return components.joined(separator: "+")
    }
}
