import PomeloCoreKit
import SwiftUI

public struct LogsView: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState

    @State private var searchQuery = ""
    @State private var selectedLevel: String = "all"
    @State private var autoScroll = true

    private let levels = ["all", "debug", "info", "warning", "error"]

    public init(appState: PomeloAppState) {
        self.appState = appState
    }

    public var body: some View {
        let s = appState.strings
        let visibleLogs = filteredLogs()

        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    PomeloGlassContainer(spacing: 10) {
                        HStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(palette.textMuted)
                                TextField(s.searchLogsPlaceholder, text: $searchQuery)
                                    .textFieldStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .pomeloGlassCapsule(interactive: false)

                            Picker("", selection: $selectedLevel) {
                                ForEach(levels, id: \.self) { level in
                                    Text(level.uppercased()).tag(level)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 110)

                            Toggle(s.autoScroll, isOn: $autoScroll)
                                .toggleStyle(.checkbox)
                                .font(.caption)

                            Button {
                                appState.logsPaused.toggle()
                            } label: {
                                Label(
                                    appState.logsPaused ? s.resume : s.pause,
                                    systemImage: appState.logsPaused ? "play.fill" : "pause.fill"
                                )
                                .font(.caption.weight(.semibold))
                            }
                            .pomeloGlassButton()

                            Button {
                                let text = visibleLogs.map { "[\($0.type.uppercased())] \($0.payload)" }.joined(separator: "\n")
                                appState.copyToPasteboard(text, toastMessage: s.isEn ? "Logs copied" : "已复制日志")
                            } label: {
                                Image(systemName: "doc.on.doc")
                            }
                            .pomeloGlassButton()
                            .help(s.copyAll)

                            Button {
                                appState.logs.removeAll()
                            } label: {
                                Image(systemName: "trash")
                            }
                            .pomeloGlassButton()
                            .help(s.clear)
                        }
                    }

                    if !appState.vpnState.isConnected && visibleLogs.isEmpty {
                        ContentUnavailableView(
                            s.navLogs,
                            systemImage: "terminal",
                            description: Text(s.connectFirstHint)
                        )
                        .frame(maxWidth: .infinity, minHeight: 360)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(visibleLogs) { entry in
                                HStack(alignment: .top, spacing: 10) {
                                    Text(timeString(entry.timestamp))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(palette.textMuted)

                                    Text(entry.type.uppercased())
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(levelColor(entry.type).opacity(0.18)))
                                        .foregroundStyle(levelColor(entry.type))

                                    Text(entry.payload)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundStyle(palette.textPrimary)
                                        .textSelection(.enabled)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .id(entry.id)
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .pomeloScrollEdgeGlass()
            .onChange(of: visibleLogs.count) { _, _ in
                if autoScroll, let last = visibleLogs.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    private func filteredLogs() -> [LogEntry] {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return appState.logs.filter { entry in
            let levelOk = selectedLevel == "all" || entry.type.lowercased() == selectedLevel
            let textOk = needle.isEmpty || entry.payload.lowercased().contains(needle)
            return levelOk && textOk
        }
    }

    private func levelColor(_ type: String) -> Color {
        switch type.lowercased() {
        case "error", "err": return palette.accentCoral
        case "warning", "warn": return palette.accentYellowText
        case "debug": return palette.accentPurple
        default: return palette.accentMintDark
        }
    }

    private func timeString(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df.string(from: date)
    }
}
