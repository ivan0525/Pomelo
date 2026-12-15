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

                if !stage.blocksDismiss {
                    Button(s.cancel) {
                        cancelAndDismiss()
                    }
                }

                actionButtons(s)
            }
        }
        .padding(22)
        .frame(width: 480)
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
                        NSApp.terminate(nil)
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
                        NSApp.terminate(nil)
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
