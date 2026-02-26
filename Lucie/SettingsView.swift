import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var recorder: KeyboardRecorder
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                Section("键盘收集设置") {
                    Toggle(
                        isOn: Binding(
                            get: { recorder.isRecordingEnabled },
                            set: { recorder.setRecordingEnabled($0) }
                        )
                    ) {
                        SettingsIconLabel(
                            title: "键盘记录",
                            systemImage: "keyboard"
                        )
                    }
                    .toggleStyle(.switch)
                    .padding(.vertical, 4)

                    Toggle(
                        isOn: Binding(
                            get: { recorder.isModifierRecordingEnabled },
                            set: { recorder.setModifierRecordingEnabled($0) }
                        )
                    ) {
                        SettingsIconLabel(
                            title: "记录非常规输入（Cmd/Shift 等）",
                            systemImage: "command.square"
                        )
                    }
                    .toggleStyle(.switch)
                    .padding(.vertical, 4)

                    LabeledContent {
                        Text(recorder.isMonitoring ? "运行中" : "未运行")
                            .foregroundStyle(recorder.isMonitoring ? .green : .gray)
                    } label: {
                        SettingsIconLabel(
                            title: "监听状态",
                            systemImage: "dot.radiowaves.left.and.right"
                        )
                    }
                    .padding(.vertical, 4)
                }

                Section("权限设置") {
                    LabeledContent {
                        if recorder.accessibilityGranted {
                            Text("已授权")
                                .foregroundStyle(.green)
                        } else {
                            Button("点击打开辅助功能设置") {
                                recorder.openAccessibilitySettings()
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                    } label: {
                        SettingsIconLabel(
                            title: "辅助功能权限",
                            systemImage: recorder.accessibilityGranted ? "checkmark.shield" : "exclamationmark.shield"
                        )
                    }
                    .padding(.vertical, 4)

                    LabeledContent {
                        if recorder.inputMonitoringGranted {
                            Text("已授权")
                                .foregroundStyle(.green)
                        } else {
                            Button("点击打开输入监控设置") {
                                recorder.openInputMonitoringSettings()
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                    } label: {
                        SettingsIconLabel(
                            title: "输入监控权限",
                            systemImage: recorder.inputMonitoringGranted ? "checkmark.circle" : "xmark.circle"
                        )
                    }
                    .padding(.vertical, 4)
                }
            }
            .listStyle(.inset)
            .navigationTitle("设置")
            .onAppear {
                recorder.refreshAccessibilityStatus()
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else {
                    return
                }
                recorder.refreshAccessibilityStatus()
            }
        }
    }
}
