//
//  ContentView.swift
//  Lucie
//
//  Created by jingfelix on 2026/2/25.
//

import SwiftData
import SwiftUI

private enum SidebarDestination: String, CaseIterable, Identifiable {
    case records
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .records:
            return "记录"
        case .settings:
            return "设置"
        }
    }

    var icon: String {
        switch self {
        case .records:
            return "list.bullet.rectangle.portrait"
        case .settings:
            return "gearshape"
        }
    }

    var tint: Color {
        switch self {
        case .records:
            return .blue
        case .settings:
            return .gray
        }
    }
}

struct ContentView: View {
    @State private var selectedDestination: SidebarDestination? = .records

    var body: some View {
        NavigationSplitView {
            List(SidebarDestination.allCases, selection: $selectedDestination) { destination in
                SettingsIconLabel(
                    title: destination.title,
                    systemImage: destination.icon,
                    tint: destination.tint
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

private struct RecordsView: View {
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
                systemImage: "keyboard",
                tint: .blue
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

private struct SettingsView: View {
    @EnvironmentObject private var recorder: KeyboardRecorder

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(
                        isOn: Binding(
                            get: { recorder.isRecordingEnabled },
                            set: { recorder.setRecordingEnabled($0) }
                        )
                    ) {
                        SettingsIconLabel(
                            title: "键盘记录",
                            systemImage: "keyboard",
                            tint: .blue
                        )
                    }
                    .toggleStyle(.switch)

                    LabeledContent {
                        Text(recorder.isMonitoring ? "运行中" : "未运行")
                            .foregroundStyle(.secondary)
                    } label: {
                        SettingsIconLabel(
                            title: "监听状态",
                            systemImage: "dot.radiowaves.left.and.right",
                            tint: recorder.isMonitoring ? .green : .gray
                        )
                    }

                    LabeledContent {
                        Text(recorder.accessibilityGranted ? "已授权" : "未授权")
                            .foregroundStyle(recorder.accessibilityGranted ? .green : .secondary)
                    } label: {
                        SettingsIconLabel(
                            title: "辅助功能权限",
                            systemImage: recorder.accessibilityGranted ? "checkmark.shield" : "exclamationmark.shield",
                            tint: recorder.accessibilityGranted ? .green : .orange
                        )
                    }
                }

                Section("权限操作") {
                    SettingsActionRow(title: "请求授权", systemImage: "checkmark.shield", tint: .blue) {
                        recorder.requestAccessibilityPermission()
                    }
                    SettingsActionRow(title: "打开系统设置", systemImage: "gear", tint: .gray) {
                        recorder.openPrivacySettings()
                    }
                    SettingsActionRow(title: "刷新状态", systemImage: "arrow.clockwise", tint: .blue) {
                        recorder.refreshAccessibilityStatus()
                    }
                }
            }
            .listStyle(.inset)
            .navigationTitle("设置")
        }
    }
}

private struct SettingsIconLabel: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        Label {
            Text(title)
        } icon: {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(tint.gradient)
                .frame(width: 22, height: 22)
                .overlay {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
        }
    }
}

private struct SettingsActionRow: View {
    let title: String
    let systemImage: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                SettingsIconLabel(title: title, systemImage: systemImage, tint: tint)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
