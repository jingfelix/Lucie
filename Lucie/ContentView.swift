import SwiftUI

struct ContentView: View {
    @State private var selectedDestination: SidebarDestination? = .records

    var body: some View {
        NavigationSplitView {
            List(SidebarDestination.allCases, selection: $selectedDestination) { destination in
                SettingsIconLabel(
                    title: destination.title,
                    systemImage: destination.icon
                )
                    .tag(destination)
            }
            .navigationTitle("Lucie")
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 150, ideal: 170)
        } detail: {
            switch selectedDestination ?? .records {
            case .records:
                RecordsView()
            case .settings:
                SettingsView()
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
}
