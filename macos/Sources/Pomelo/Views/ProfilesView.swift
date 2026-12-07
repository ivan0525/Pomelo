import AppKit
import PomeloCoreKit
import SwiftUI
import UniformTypeIdentifiers

public struct ProfilesView: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState

    @State private var showImportUrlSheet = false
    @State private var showPasteSheet = false
    @State private var editingProfile: Profile?
    @State private var renamingProfile: Profile?
    @State private var renameText = ""
    @State private var isUpdatingAll = false
    @State private var isDropTargeted = false

    public init(appState: PomeloAppState) {
        self.appState = appState
    }

    public var body: some View {
        let s = appState.strings

        ScrollView {
            VStack(spacing: 16) {
                PomeloGlassContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        Spacer()

                        if appState.profiles.contains(where: \.isRemote) {
                            Button {
                                Task {
                                    isUpdatingAll = true
                                    await appState.updateAllProfiles()
                                    isUpdatingAll = false
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    if isUpdatingAll {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                    }
                                    Text(s.updateAll)
                                }
                                .font(.system(size: 13, weight: .semibold))
                            }
                            .pomeloGlassButton()
                            .disabled(isUpdatingAll)
                        }

                        Menu {
                            Button {
                                showImportUrlSheet = true
                            } label: {
                                Label(s.importFromUrl, systemImage: "link")
                            }
                            Button {
                                pickLocalYamlFile()
                            } label: {
                                Label(s.importLocalFile, systemImage: "doc")
                            }
                            Button {
                                showPasteSheet = true
                            } label: {
                                Label(s.pasteShareLinks, systemImage: "doc.on.clipboard")
                            }
                        } label: {
                            Label(s.importProfile, systemImage: "plus")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .pomeloGlassButton(prominent: true)
                    }
                }

                if appState.profiles.isEmpty {
                    ContentUnavailableView {
                        Label(s.noProfilesTitle, systemImage: "doc.badge.plus")
                    } description: {
                        Text(s.noProfilesDesc)
                    } actions: {
                        HStack(spacing: 10) {
                            Button(s.importFromUrl) { showImportUrlSheet = true }
                                .pomeloGlassButton(prominent: true)
                            Button(s.importLocalFile) { pickLocalYamlFile() }
                                .pomeloGlassButton()
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 380)
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(appState.profiles) { profile in
                            ProfileCardRow(
                                appState: appState,
                                profile: profile,
                                isActive: profile.id == appState.activeProfileId,
                                onEdit: { editingProfile = profile },
                                onRename: {
                                    renamingProfile = profile
                                    renameText = profile.name
                                }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .pomeloScrollEdgeGlass()
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [8, 6]))
                    .background(Color.accentColor.opacity(0.12))
                    .padding(16)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedFiles(providers)
        }
        .sheet(isPresented: $showImportUrlSheet) {
            ImportURLSheet(appState: appState)
        }
        .sheet(isPresented: $showPasteSheet) {
            PasteConfigSheet(appState: appState)
        }
        .sheet(item: $editingProfile) { profile in
            EditProfileYAMLSheet(appState: appState, profile: profile)
        }
        .alert(s.rename, isPresented: Binding(
            get: { renamingProfile != nil },
            set: { if !$0 { renamingProfile = nil } }
        )) {
            TextField(s.profileNameLabel, text: $renameText)
            Button(s.cancel, role: .cancel) { renamingProfile = nil }
            Button(s.save) {
                if let p = renamingProfile {
                    appState.renameProfile(p, newName: renameText)
                }
                renamingProfile = nil
            }
        }
    }

    private func pickLocalYamlFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "yaml") ?? .plainText, UTType(filenameExtension: "yml") ?? .plainText, .plainText]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importFileURL(url)
    }

    private func handleDroppedFiles(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
            Task { @MainActor in
                importFileURL(url)
            }
        }
        return true
    }

    private func importFileURL(_ url: URL) {
        let baseName = url.deletingPathExtension().lastPathComponent
        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            appState.showToast("Failed to read \(url.lastPathComponent)", isError: true)
            return
        }
        Task {
            do {
                try await appState.importLocalContent(name: baseName, content: content)
            } catch {
                appState.showToast(error.localizedDescription, isError: true)
            }
        }
    }
}

private struct ProfileCardRow: View {
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState
    let profile: Profile
    let isActive: Bool
    let onEdit: () -> Void
    let onRename: () -> Void

    @State private var isUpdating = false

    var body: some View {
        let s = appState.strings

        PomeloSurfaceCard(
            cornerRadius: 16,
            padding: 16,
            highlightedBorderColor: isActive ? Color.accentColor.opacity(0.75) : nil
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Button {
                        Task { await appState.selectProfile(profile) }
                    } label: {
                        Image(systemName: isActive ? "largecircle.fill.circle" : "circle")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(isActive ? Color.accentColor : palette.textMuted)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(profile.name)
                                .font(.system(size: 15.5, weight: .bold))
                                .foregroundStyle(palette.textPrimary)

                            if isActive {
                                Text(s.activeTag)
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }

                        Text("\(PomeloFormatters.formatRelativeTime(profile.updatedAt, isEn: s.isEn)) · \(profile.nodeCount) \(s.nodesUnit)")
                            .font(.caption)
                            .foregroundStyle(palette.textSecondary)
                    }

                    Spacer()

                    if profile.isRemote {
                        Button {
                            Task {
                                isUpdating = true
                                await appState.updateProfile(profile)
                                isUpdating = false
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if isUpdating {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                                Text(s.update)
                            }
                            .font(.caption.weight(.semibold))
                        }
                        .pomeloGlassButton()
                        .disabled(isUpdating)
                    }

                    Menu {
                        Button(s.editYaml, action: onEdit)
                        Button(s.rename, action: onRename)
                        if let url = profile.url, !url.isEmpty {
                            Button(s.copyUrl) {
                                appState.copyToPasteboard(url, toastMessage: s.isEn ? "URL copied" : "已复制订阅链接")
                            }
                        }
                        Divider()
                        Button(s.deleteAction, role: .destructive) {
                            Task { await appState.deleteProfile(profile) }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 16))
                            .foregroundStyle(palette.textSecondary)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 28)
                }

                if let info = profile.userInfo, info.totalBytes > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.bgCardSoft)
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color.accentColor, palette.accentBlue],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: max(6, geo.size.width * info.usedRatio))
                            }
                        }
                        .frame(height: 6)

                        HStack {
                            Text("\(s.usedTraffic) \(PomeloFormatters.formatBytes(info.usedBytes)) / \(PomeloFormatters.formatBytes(info.totalBytes))")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(palette.textSecondary)
                            Spacer()
                            if let expireAt = info.expireAt {
                                Text("\(s.expiresPrefix): \(PomeloFormatters.formatDate(expireAt))")
                                    .font(.caption2)
                                    .foregroundStyle(info.isExpired ? palette.accentCoral : palette.textSecondary)
                            }
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !isActive {
                    Task { await appState.selectProfile(profile) }
                }
            }
        }
    }
}

private struct ImportURLSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var appState: PomeloAppState

    @State private var urlText = ""
    @State private var nameText = ""
    @State private var isSubmitting = false
    @State private var errorMsg: String?

    var body: some View {
        let s = appState.strings
        VStack(alignment: .leading, spacing: 14) {
            Text(s.importFromUrl)
                .font(.headline)

            TextField(s.subscriptionUrlLabel, text: $urlText)
                .textFieldStyle(.roundedBorder)

            TextField(s.profileNameLabel, text: $nameText)
                .textFieldStyle(.roundedBorder)

            if let errorMsg {
                Text(errorMsg)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button(s.cancel) { dismiss() }
                Button {
                    submit()
                } label: {
                    if isSubmitting {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(s.confirm)
                    }
                }
                .pomeloGlassButton(prominent: true)
                .disabled(urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSubmitting)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private func submit() {
        isSubmitting = true
        errorMsg = nil
        Task {
            do {
                try await appState.importSubscriptionURL(
                    url: urlText,
                    customName: nameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : nameText
                )
                dismiss()
            } catch {
                errorMsg = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}

private struct PasteConfigSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var appState: PomeloAppState

    @State private var nameText = ""
    @State private var rawContent = ""
    @State private var isSubmitting = false
    @State private var errorMsg: String?

    var body: some View {
        let s = appState.strings
        VStack(alignment: .leading, spacing: 12) {
            Text(s.pasteShareLinks)
                .font(.headline)

            TextField(s.profileNameLabel, text: $nameText)
                .textFieldStyle(.roundedBorder)

            TextEditor(text: $rawContent)
                .font(.system(.body, design: .monospaced))
                .frame(height: 240)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.secondary.opacity(0.25))
                )

            if let errorMsg {
                Text(errorMsg)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button(s.cancel) { dismiss() }
                Button(s.confirm) {
                    isSubmitting = true
                    errorMsg = nil
                    Task {
                        do {
                            try await appState.importLocalContent(name: nameText, content: rawContent)
                            dismiss()
                        } catch {
                            errorMsg = error.localizedDescription
                        }
                        isSubmitting = false
                    }
                }
                .pomeloGlassButton(prominent: true)
                .disabled(rawContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSubmitting)
            }
        }
        .padding(20)
        .frame(width: 540)
    }
}

private struct EditProfileYAMLSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var appState: PomeloAppState
    let profile: Profile

    @State private var content = ""
    @State private var isSaving = false
    @State private var errorMsg: String?

    var body: some View {
        let s = appState.strings
        VStack(alignment: .leading, spacing: 12) {
            Text("\(s.editYaml) — \(profile.name)")
                .font(.headline)

            TextEditor(text: $content)
                .font(.system(size: 12.5, design: .monospaced))
                .frame(minHeight: 360)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.secondary.opacity(0.25))
                )

            if let errorMsg {
                Text(errorMsg)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button(s.cancel) { dismiss() }
                Button(s.save) {
                    isSaving = true
                    errorMsg = nil
                    Task {
                        do {
                            try await appState.saveProfileContent(profile, newContent: content)
                            dismiss()
                        } catch {
                            errorMsg = error.localizedDescription
                        }
                        isSaving = false
                    }
                }
                .pomeloGlassButton(prominent: true)
                .disabled(isSaving)
            }
        }
        .padding(20)
        .frame(width: 680, height: 500)
        .onAppear {
            content = appState.storage.readProfileContent(profile) ?? ""
        }
    }
}
