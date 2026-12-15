import AppKit
import PomeloCoreKit
import SwiftUI

private enum OtaStage: Equatable {
    case prompt
    case downloading(received: Int64, total: Int64?)
    case verifying
    case preparing
    case authorizing
    case installing
    case manualReady(fileURL: URL)
    case error(message: String, cachedInstallerURL: URL?, staged: StagedMacUpdate?)

    var blocksDismiss: Bool {
        switch self {
        case .authorizing, .installing:
            return true
        case .prompt, .downloading, .verifying, .preparing, .manualReady, .error:
            return false
        }
    }
}

public struct MacOtaUpdateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState
    let release: AppReleaseInfo

    @State private var stage: OtaStage = .prompt
    @State private var targetStatus: MacUpdateTargetStatus = MacUpdateInstaller.evaluateTarget()
    @State private var activeTask: Task<Void, Never>?
    @State private var isHandingOffToHelper = false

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
                        ReleaseNotesMarkdownView(markdown: notes)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 200)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.bgCardSoft)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(palette.borderSubtle, lineWidth: 1)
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

                if !stage.blocksDismiss {
                    Button(s.cancel) {
                        cancelAndDismiss()
                    }
                }

                actionButtons(s)
            }
        }
        .padding(22)
        .frame(width: 500)
        .interactiveDismissDisabled(stage.blocksDismiss)
        .onAppear {
            targetStatus = MacUpdateInstaller.evaluateTarget()
        }
        .onDisappear {
            if !isHandingOffToHelper {
                activeTask?.cancel()
                activeTask = nil
                if case .error(_, _, let staged) = stage {
                    staged?.cleanupStaging()
                }
            }
        }
    }

    @ViewBuilder
    private func actionButtons(_ s: AppStrings) -> some View {
        switch stage {
        case .prompt:
            if release.macAsset != nil && release.sha256SumsURL != nil {
                Button(targetStatus.isEligible ? s.updateAndRestart : s.downloadVerifiedDmg) {
                    startUpdate(cachedInstallerURL: nil, cachedStaged: nil)
                }
                .pomeloGlassButton(prominent: true)
            }
        case .downloading, .verifying, .preparing, .authorizing, .installing:
            EmptyView()
        case .manualReady(let fileURL):
            Button(s.revealInFinder) {
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            }
            .pomeloGlassButton()

            Button(s.openInstaller) {
                NSWorkspace.shared.open(fileURL)
                dismiss()
            }
            .pomeloGlassButton(prominent: true)
        case .error(_, let cachedInstallerURL, let cachedStaged):
            if let cachedInstallerURL,
               FileManager.default.fileExists(atPath: cachedInstallerURL.path) {
                Button(s.openInstaller) {
                    cachedStaged?.cleanupStaging()
                    NSWorkspace.shared.open(cachedInstallerURL)
                    dismiss()
                }
                .pomeloGlassButton()
            }
            if release.macAsset != nil && release.sha256SumsURL != nil {
                let hasVerifiedFile = cachedStaged != nil
                    || (cachedInstallerURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false)
                let label = (targetStatus.isEligible && hasVerifiedFile)
                    ? s.installAndRestart
                    : (targetStatus.isEligible ? s.updateAndRestart : s.downloadVerifiedDmg)
                Button(label) {
                    startUpdate(cachedInstallerURL: cachedInstallerURL, cachedStaged: cachedStaged)
                }
                .pomeloGlassButton(prominent: true)
            }
        }
    }

    @ViewBuilder
    private func stageContent(_ s: AppStrings) -> some View {
        switch stage {
        case .prompt:
            if let notice = ineligibilityNotice(s) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(palette.textSecondary)
                    Text(notice)
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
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
            progressRow(s.verifyingSha256)
        case .preparing:
            progressRow(s.preparingUpdate)
        case .authorizing:
            progressRow(s.waitingForAuthorization)
        case .installing:
            progressRow(s.installingUpdate)
        case .manualReady:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill")
                        .foregroundStyle(palette.accentMintDark)
                    Text(s.verifiedReadyToInstall)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accentMintDark)
                }
                Text(s.updateManualFallbackHint)
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }
        case .error(let msg, _, _):
            Text(msg)
                .font(.caption)
                .foregroundStyle(palette.accentCoral)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    private func progressRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.textSecondary)
        }
    }

    private func ineligibilityNotice(_ s: AppStrings) -> String? {
        guard case .ineligible(let reason) = targetStatus else { return nil }
        switch reason {
        case .readOnlyVolume, .appTranslocated:
            return s.updateReadOnlyNotice
        case .notAppBundle:
            return s.updateNotAppBundleNotice
        }
    }

    private func cancelAndDismiss() {
        activeTask?.cancel()
        activeTask = nil
        if !isHandingOffToHelper, case .error(_, _, let staged) = stage {
            staged?.cleanupStaging()
        }
        dismiss()
    }

    private func startUpdate(cachedInstallerURL: URL?, cachedStaged: StagedMacUpdate?) {
        activeTask?.cancel()
        let updatesDir = appState.updatesDirectoryURL
        let currentStatus = MacUpdateInstaller.evaluateTarget()
        targetStatus = currentStatus

        activeTask = Task { @MainActor in
            var installerURL: URL? = cachedInstallerURL
            var staged: StagedMacUpdate? = cachedStaged

            if let existing = installerURL, !FileManager.default.fileExists(atPath: existing.path) {
                installerURL = nil
            }
            if let existingStaged = staged,
               !FileManager.default.fileExists(atPath: existingStaged.stagedAppURL.path) {
                existingStaged.cleanupStaging()
                staged = nil
            }

            do {
                if staged == nil && installerURL == nil {
                    stage = .downloading(received: 0, total: release.macAsset?.sizeBytes)
                    installerURL = try await appState.updateService.downloadAndVerifyInstaller(
                        release: release,
                        destinationDirectory: updatesDir,
                        onProgress: { received, total in
                            Task { @MainActor in
                                if case .downloading = stage {
                                    stage = .downloading(received: received, total: total)
                                }
                            }
                        },
                        onVerifying: {
                            Task { @MainActor in
                                if case .downloading = stage {
                                    stage = .verifying
                                }
                            }
                        }
                    )
                }

                try Task.checkCancellation()

                if !currentStatus.isEligible, let installerURL {
                    staged?.cleanupStaging()
                    stage = .manualReady(fileURL: installerURL)
                    return
                }

                if staged == nil, let installerURL {
                    stage = .preparing
                    staged = try await MacUpdateInstaller.prepareUpdate(
                        installerURL: installerURL,
                        updatesDirectory: updatesDir,
                        expectedVersion: release.version,
                        tunEnabled: appState.settings.tunEnabled
                    )
                }

                try Task.checkCancellation()

                guard let readyStaged = staged else {
                    stage = .error(
                        message: MacUpdateInstallError.appBundleNotFound.localizedDescription,
                        cachedInstallerURL: installerURL,
                        staged: nil
                    )
                    return
                }

                let prompt = appState.strings.updateAdminPrompt(syncTunHelper: readyStaged.syncTunHelper)

                if readyStaged.willRequestElevation {
                    // Request administrator permission before stopping pomelo-core so cancelling
                    // keeps the active VPN connection uninterrupted.
                    stage = .authorizing
                    let launchResult = await MacUpdateInstaller.launchHelper(
                        for: readyStaged,
                        updatesDirectory: updatesDir,
                        adminPrompt: prompt
                    )
                    switch launchResult {
                    case .launched:
                        isHandingOffToHelper = true
                        stage = .installing
                        await appState.prepareForSelfUpdateExit()
                        appState.terminateForSelfUpdate()
                    case .cancelled:
                        stage = .error(
                            message: appState.strings.updateAuthCancelled,
                            cachedInstallerURL: readyStaged.installerURL,
                            staged: readyStaged
                        )
                    case .failed(let detail):
                        stage = .error(
                            message: detail,
                            cachedInstallerURL: readyStaged.installerURL,
                            staged: readyStaged
                        )
                    }
                } else {
                    stage = .installing
                    await appState.prepareForSelfUpdateExit()
                    let launchResult = await MacUpdateInstaller.launchHelper(
                        for: readyStaged,
                        updatesDirectory: updatesDir,
                        adminPrompt: prompt
                    )
                    switch launchResult {
                    case .launched:
                        isHandingOffToHelper = true
                        appState.terminateForSelfUpdate()
                    case .cancelled:
                        stage = .error(
                            message: appState.strings.updateAuthCancelled,
                            cachedInstallerURL: readyStaged.installerURL,
                            staged: readyStaged
                        )
                    case .failed(let detail):
                        stage = .error(
                            message: detail,
                            cachedInstallerURL: readyStaged.installerURL,
                            staged: readyStaged
                        )
                    }
                }
            } catch is CancellationError {
                staged?.cleanupStaging()
                if case .downloading = stage {
                    stage = .prompt
                } else if case .verifying = stage {
                    stage = .prompt
                } else if case .preparing = stage {
                    stage = .prompt
                }
            } catch {
                if let urlErr = error as? URLError, urlErr.code == .cancelled {
                    staged?.cleanupStaging()
                    stage = .prompt
                    return
                }
                stage = .error(
                    message: error.localizedDescription,
                    cachedInstallerURL: installerURL,
                    staged: staged
                )
            }
        }
    }
}

private struct ReleaseNotesMarkdownView: View {
    @Environment(\.pomeloPalette) private var palette
    private let markdown: String
    private let blocks: [ReleaseNotesBlock]

    init(markdown: String) {
        self.markdown = markdown
        self.blocks = ReleaseNotesMarkdownParser.parse(markdown)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if blocks.isEmpty {
                Text(markdown)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(blocks.enumerated()), id: \.offset) { idx, block in
                    blockView(block, isFirst: idx == 0)
                }
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func blockView(_ block: ReleaseNotesBlock, isFirst: Bool) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(inlineAttributed(text, emphasizeAll: true))
                .font(headingFont(for: level))
                .foregroundStyle(palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, isFirst ? 0 : (level <= 2 ? 8 : 6))
                .padding(.bottom, level <= 2 ? 2 : 0)

        case .paragraph(let text):
            Text(inlineAttributed(text))
                .font(.system(size: 12))
                .lineSpacing(3)
                .foregroundStyle(palette.textPrimary.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)

        case .bulletItem(let indent, let text):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(indent == 0 ? "•" : "◦")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.textSecondary)
                Text(inlineAttributed(text))
                    .font(.system(size: 12))
                    .lineSpacing(3)
                    .foregroundStyle(palette.textPrimary.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, CGFloat(indent) * 14 + 2)

        case .orderedItem(let indent, let number, let text):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(number).")
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(palette.textSecondary)
                Text(inlineAttributed(text))
                    .font(.system(size: 12))
                    .lineSpacing(3)
                    .foregroundStyle(palette.textPrimary.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, CGFloat(indent) * 14 + 2)

        case .blockquote(let text):
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(palette.textMuted.opacity(0.45))
                    .frame(width: 2.5)
                Text(inlineAttributed(text))
                    .font(.system(size: 12))
                    .lineSpacing(3)
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 2)

        case .codeBlock(_, let code):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(palette.isDark ? Color.black.opacity(0.28) : Color.black.opacity(0.05))
            )

        case .thematicBreak:
            Divider()
                .padding(.vertical, 4)
        }
    }

    private func headingFont(for level: Int) -> Font {
        switch level {
        case 1: return .system(size: 14, weight: .bold)
        case 2: return .system(size: 13, weight: .bold)
        case 3: return .system(size: 12, weight: .semibold)
        default: return .system(size: 11.5, weight: .semibold)
        }
    }

    private func inlineAttributed(_ raw: String, emphasizeAll: Bool = false) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            allowsExtendedAttributes: false,
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        var attributed = (try? AttributedString(markdown: raw, options: options)) ?? AttributedString(raw)
        let codeBg = palette.isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)

        for run in attributed.runs {
            let range = run.range
            if let link = run.link {
                let scheme = link.scheme?.lowercased()
                if scheme == "http" || scheme == "https" {
                    attributed[range].foregroundColor = Color.accentColor
                } else {
                    attributed[range].link = nil
                }
            }
            if let intent = run.inlinePresentationIntent {
                if intent.contains(.code) {
                    attributed[range].font = .system(size: 11, design: .monospaced)
                    attributed[range].backgroundColor = codeBg
                    attributed[range].foregroundColor = palette.textPrimary
                } else if intent.contains(.stronglyEmphasized) && !emphasizeAll {
                    attributed[range].foregroundColor = palette.textPrimary
                }
            }
        }
        return attributed
    }
}
