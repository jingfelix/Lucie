import SwiftData
import SwiftUI

struct RecordsView: View {
    @Query(sort: \KeystrokeSession.startedAt, order: .reverse) private var sessions: [KeystrokeSession]

    var body: some View {
        NavigationStack {
            List {
                if sessions.isEmpty {
                    ContentUnavailableView(
                        "暂无记录",
                        systemImage: "keyboard",
                        description: Text("开始输入后会自动创建会话并显示在这里。")
                    )
                } else {
                    ForEach(sessions) { session in
                        NavigationLink {
                            SessionDetailView(session: session)
                        } label: {
                            SessionRow(session: session)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .navigationTitle("输入记录")
        }
    }
}

private struct SessionRow: View {
    let session: KeystrokeSession

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            SettingsIconLabel(
                title: session.startedAt.formatted(date: .abbreviated, time: .shortened),
                systemImage: "keyboard"
            )
            Text("\(session.eventCount) 次按键 · \(Duration.seconds(session.duration).formatted(.units(width: .abbreviated)))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.leading, 30)
        }
    }
}

private struct SessionDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var showingDeleteConfirmation = false

    private let sessionID: PersistentIdentifier
    private let snapshot: SessionDetailSnapshot

    init(session: KeystrokeSession) {
        let sortedEvents = session.events.sorted(by: { $0.timestamp < $1.timestamp })
        let collectedText = sortedEvents.map { event in
            if event.eventType == "keyDown" {
                if !event.rawCharacters.isEmpty {
                    return event.rawCharacters
                }
                return "[\(event.displayText)]"
            }
            return "[\(event.displayText)]"
        }
        .joined()

        self.sessionID = session.persistentModelID
        self.snapshot = SessionDetailSnapshot(
            startedAt: session.startedAt,
            endedAt: session.endedAt,
            eventCount: session.eventCount,
            duration: session.duration,
            collectedText: collectedText
        )
    }

    var body: some View {
        List {
            Section("会话摘要") {
                LabeledContent("开始", value: snapshot.startedAt.formatted(date: .abbreviated, time: .standard))
                LabeledContent("结束", value: snapshot.endedAt.formatted(date: .abbreviated, time: .standard))
                LabeledContent("按键数量", value: "\(snapshot.eventCount)")
                LabeledContent("会话时长", value: Duration.seconds(snapshot.duration).formatted(.units(width: .wide)))
            }

            Section("收集文本") {
                Text(snapshot.collectedText.isEmpty ? "暂无收集文本" : snapshot.collectedText)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .navigationTitle("会话详情")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) {
                    showingDeleteConfirmation = true
                } label: {
                    Label("删除记录", systemImage: "trash")
                }
            }
        }
        .confirmationDialog(
            "确定删除这条记录？",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive, action: deleteSession)
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复。")
        }
    }

    private func deleteSession() {
        withAnimation {
            if let target = modelContext.model(for: sessionID) as? KeystrokeSession {
                modelContext.delete(target)
            }
            try? modelContext.save()
        }
        dismiss()
    }
}

private struct SessionDetailSnapshot {
    let startedAt: Date
    let endedAt: Date
    let eventCount: Int
    let duration: TimeInterval
    let collectedText: String
}
