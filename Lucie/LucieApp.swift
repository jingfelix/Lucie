//
//  LucieApp.swift
//  Lucie
//
//  Created by jingfelix on 2026/2/25.
//

import SwiftUI
import SwiftData

@main
struct LucieApp: App {
    private let sharedModelContainer: ModelContainer
    @StateObject private var recorder: KeyboardRecorder

    init() {
        let schema = Schema([
            KeystrokeSession.self,
            KeystrokeEvent.self,
            RecorderSettings.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        let container: ModelContainer
        do {
            container = try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }

        sharedModelContainer = container
        _recorder = StateObject(wrappedValue: KeyboardRecorder(modelContext: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(recorder)
        }
        .modelContainer(sharedModelContainer)
    }
}
