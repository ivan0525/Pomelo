import PomeloCoreKit
import SwiftUI

/// Streamlined, Touch-ID / password one-click authorization wizard for macOS TUN mode.
public struct TunAuthorizationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pomeloPalette) private var palette
    @Bindable var appState: PomeloAppState

    public init(appState: PomeloAppState) {
        self.appState = appState
    }

    public var body: some View {
        let s = appState.strings

        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 48, height: 48)
                    Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(s.tunAuthSheetTitle)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    Text(s.tunAuthSheetSubtitle)
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }

            // Assurance bullets card
            VStack(alignment: .leading, spacing: 14) {
                bulletRow(
                    symbol: "touchid",
                    title: s.tunAuthBulletTouchIdTitle,
                    detail: s.tunAuthBulletTouchIdDesc
                )
                Divider()
                bulletRow(
                    symbol: "lock.shield",
                    title: s.tunAuthBulletScopeTitle,
                    detail: s.tunAuthBulletScopeDesc
                )
                Divider()
                bulletRow(
                    symbol: "arrow.uturn.backward.circle",
                    title: s.tunAuthBulletRevokeTitle,
                    detail: s.tunAuthBulletRevokeDesc
                )
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(palette.bgCardSoft)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.borderSubtle, lineWidth: 0.8)
            )

            if let errorMsg = appState.tunAuthError, !errorMsg.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(palette.accentCoral)
                        .padding(.top, 1)
                    Text(errorMsg)
                        .font(.caption)
                        .foregroundStyle(palette.accentCoral)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(palette.accentCoralBg)
                )
            }

            HStack(spacing: 10) {
                if appState.tunAuthTriggeredByConnect {
                    Button(s.tunUseSystemProxyInstead) {
                        Task { await appState.fallbackToSystemProxyAndConnect() }
                    }
                    .pomeloGlassButton()
                    .disabled(appState.isAuthorizingTun)
                }

                Spacer()

                Button(s.cancel) {
                    appState.tunAuthError = nil
                    dismiss()
                }
                .disabled(appState.isAuthorizingTun)

                Button {
                    Task { await appState.authorizeAndEnableTun() }
                } label: {
                    HStack(spacing: 6) {
                        if appState.isAuthorizingTun {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "touchid")
                        }
                        Text(s.tunAuthorizeAndEnable)
                    }
                }
                .pomeloGlassButton(prominent: true)
                .disabled(appState.isAuthorizingTun)
            }
        }
        .padding(22)
        .frame(width: 490)
    }

    private func bulletRow(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 22, height: 22)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
