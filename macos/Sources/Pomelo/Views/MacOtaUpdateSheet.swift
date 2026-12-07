import AppKit
import PomeloCoreKit
import SwiftUI

private enum OtaStage: Equatable {
    case prompt
    case downloading(received: Int64, total: Int64?)
    case verifying
    case ready(fileURL: URL)
    case error(String)
}

public struct MacOtaUpdateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState
    let release: AppReleaseInfo

    @State private var stage: OtaStage = .prompt

    public init(appState: PomeloAppState, release: AppReleaseInfo) {
        self.appState = appState
        self.release = release
    }

    public var body: some View {
        let s = appState.strings

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: "arrow.down.app.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(s.updateAvailableTitle) · v\(release.version)")
                        .font(.headline)
                        .foregroundStyle(palette.textPrimary)
                    if let asset = release.macAsset {
                        Text("\(asset.name) (\(PomeloFormatters.formatBytes(asset.sizeBytes)))")
                            .font(.caption.monospaced())
                            .foregroundStyle(palette.textSecondary)
                    }
                }
                Spacer()
            }

            if let notes = release.releaseNotes, !notes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(s.viewReleaseNotes)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.textSecondary)
                    ScrollView {
                        Text(notes)
                            .font(.caption)
                            .foregroundStyle(palette.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: 150)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.bgCardSoft)
                    )
                }
            }

            stageContent(s)

            HStack {
                if let url = URL(string: release.htmlURL) {
                    Link(s.openReleasePage, destination: url)
                        .font(.caption)
                }
                Spacer()
                Button(s.cancel) { dismiss() }

                switch stage {
                case .prompt, .error:
                    if release.macAsset != nil && release.sha256SumsURL != nil {
                        Button(s.downloadVerifiedDmg) {
                            startDownload()
                        }
                        .pomeloGlassButton(prominent: true)
                    }
                case .downloading, .verifying:
                    EmptyView()
                case .ready(let fileURL):
                    Button(s.revealInFinder) {
                        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                    }
                    .pomeloGlassButton()

                    Button(s.openInstaller) {
                        NSWorkspace.shared.open(fileURL)
                        dismiss()
                    }
                    .pomeloGlassButton(prominent: true)
                }
            }
        }
        .padding(22)
        .frame(width: 480)
    }

    @ViewBuilder
    private func stageContent(_ s: AppStrings) -> some View {
        switch stage {
        case .prompt:
            EmptyView()
        case .downloading(let received, let total):
            VStack(alignment: .leading, spacing: 6) {
                let fraction: Double? = {
                    guard let total, total > 0 else { return nil }
                    return min(max(Double(received) / Double(total), 0), 1)
                }()
                if let fraction {
                    ProgressView(value: fraction)
                } else {
                    ProgressView()
                }
                HStack {
                    Text(s.downloadingProgress)
                    Spacer()
                    if let total, total > 0 {
                        Text("\(PomeloFormatters.formatBytes(received)) / \(PomeloFormatters.formatBytes(total))")
                            .monospacedDigit()
                    } else {
                        Text(PomeloFormatters.formatBytes(received))
                            .monospacedDigit()
                    }
                }
                .font(.caption)
                .foregroundStyle(palette.textSecondary)
            }
        case .verifying:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(s.verifyingSha256)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.textSecondary)
            }
        case .ready:
            HStack(spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(palette.accentMintDark)
                Text(s.verifiedReadyToInstall)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accentMintDark)
            }
        case .error(let msg):
            Text(msg)
                .font(.caption)
                .foregroundStyle(palette.accentCoral)
        }
    }

    private func startDownload() {
        let dlDir = appState.storage.baseDirectory.appendingPathComponent("updates", isDirectory: true)
        stage = .downloading(received: 0, total: release.macAsset?.sizeBytes)
        Task {
            do {
                let fileURL = try await appState.updateService.downloadAndVerifyInstaller(
                    release: release,
                    destinationDirectory: dlDir
                ) { received, total in
                    Task { @MainActor in
                        if let total, total > 0, received >= total {
                            stage = .verifying
                        } else {
                            stage = .downloading(received: received, total: total)
                        }
                    }
                }
                stage = .ready(fileURL: fileURL)
            } catch {
                stage = .error(error.localizedDescription)
            }
        }
    }
}
