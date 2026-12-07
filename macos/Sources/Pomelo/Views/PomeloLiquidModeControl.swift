import PomeloCoreKit
import SwiftUI

/// Smooth, spring-animated, mouse-draggable macOS 26 Liquid Glass segmented control
/// for switching routing modes (`Rule` / `Global` / `Direct`).
///
/// Uses an inverted mask for inactive labels (preventing text from sitting inside
/// the glass capsule's curved bevel shader and causing ghosted edge duplication)
/// plus a foreground mask rendering razor-sharp active labels on top of the
/// sliding Liquid Glass capsule.
public struct PomeloLiquidModeControl: View {
    @Environment(\.pomeloPalette) private var palette

    public let selectedMode: ProxyMode
    public let isConnected: Bool
    public let isEn: Bool
    public let compact: Bool
    public let onSelect: (ProxyMode) -> Void

    @State private var displayedMode: ProxyMode
    @State private var dragThumbX: CGFloat? = nil
    @State private var dragStartThumbX: CGFloat? = nil
    @State private var isDragging: Bool = false
    @State private var isTransitioning: Bool = false
    @State private var transitionResetTask: Task<Void, Never>? = nil
    @State private var hoveredMode: ProxyMode? = nil

    private let modes = ProxyMode.allCases

    public init(
        selectedMode: ProxyMode,
        isConnected: Bool,
        isEn: Bool,
        compact: Bool = false,
        onSelect: @escaping (ProxyMode) -> Void
    ) {
        self.selectedMode = selectedMode
        self.isConnected = isConnected
        self.isEn = isEn
        self.compact = compact
        self.onSelect = onSelect
        self._displayedMode = State(initialValue: selectedMode)
    }

    private var trackPadding: CGFloat { compact ? 3 : 4 }

    public var body: some View {
        GeometryReader { geo in
            let count = max(1, modes.count)
            let innerWidth = max(0, geo.size.width - trackPadding * 2)
            let segmentWidth = innerWidth / CGFloat(count)
            let thumbHeight = max(0, geo.size.height - trackPadding * 2)
            let maxThumbX = max(0, innerWidth - segmentWidth)
            let selectedIndex = modes.firstIndex(of: displayedMode) ?? 0
            let snappedX = CGFloat(selectedIndex) * segmentWidth
            let currentThumbX = min(max(0, dragThumbX ?? snappedX), maxThumbX)
            let isLifted = isDragging || isTransitioning
            let thumbScale: CGSize = isDragging
                ? CGSize(width: 1.06, height: 1.16)
                : (isTransitioning
                    ? CGSize(width: 1.04, height: 1.10)
                    : CGSize(width: 1.0, height: 1.0))

            ZStack(alignment: .topLeading) {
                // Layer 1: Recessed translucent capsule track
                Capsule()
                    .fill(
                        palette.isDark
                            ? Color.white.opacity(0.06)
                            : Color.black.opacity(0.05)
                    )
                    .overlay {
                        Capsule()
                            .strokeBorder(
                                palette.isDark
                                    ? Color.white.opacity(0.11)
                                    : palette.borderSubtle,
                                lineWidth: 0.85
                            )
                    }

                // Layer 2: Inactive labels masked OUT under the glass thumb so no
                // glyphs sit behind the curved bevel edges and get ghosted/blurred.
                labelsRow(
                    width: geo.size.width,
                    height: geo.size.height,
                    segmentWidth: segmentWidth,
                    activePass: false
                )
                .mask {
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(Color.white)
                        Capsule()
                            .frame(width: segmentWidth, height: thumbHeight)
                            .scaleEffect(thumbScale)
                            .offset(x: trackPadding + currentThumbX, y: trackPadding)
                            .blendMode(.destinationOut)
                    }
                    .compositingGroup()
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                }
                .allowsHitTesting(false)

                // Layer 3: Native Liquid Glass capsule thumb
                PomeloGlassContainer(spacing: 0) {
                    Color.clear
                        .frame(width: segmentWidth, height: thumbHeight)
                        .pomeloGlassSurface(
                            clear: isLifted,
                            tint: resolvedLensTint(isLifted: isLifted),
                            interactive: true,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(palette.isDark ? 0.42 : 0.88),
                                            Color.white.opacity(palette.isDark ? 0.10 : 0.24),
                                            Color.white.opacity(palette.isDark ? 0.22 : 0.58),
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.9
                                )
                        }
                        .shadow(
                            color: Color.black.opacity(
                                palette.isDark ? (isLifted ? 0.40 : 0.22) : (isLifted ? 0.16 : 0.08)
                            ),
                            radius: isLifted ? 11 : 5,
                            y: isLifted ? 4 : 2
                        )
                        .scaleEffect(thumbScale)
                        .offset(x: trackPadding + currentThumbX, y: trackPadding)
                        .allowsHitTesting(false)
                }

                // Layer 4: Razor-sharp active labels clipped directly to the sliding thumb
                labelsRow(
                    width: geo.size.width,
                    height: geo.size.height,
                    segmentWidth: segmentWidth,
                    activePass: true
                )
                .mask {
                    ZStack(alignment: .topLeading) {
                        Capsule()
                            .frame(width: segmentWidth, height: thumbHeight)
                            .scaleEffect(thumbScale)
                            .offset(x: trackPadding + currentThumbX, y: trackPadding)
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                }
                .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    if segmentWidth > 0 {
                        let relX = location.x - trackPadding
                        let idx = min(max(Int(floor(relX / segmentWidth)), 0), count - 1)
                        if hoveredMode != modes[idx] {
                            hoveredMode = modes[idx]
                        }
                    }
                case .ended:
                    hoveredMode = nil
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        guard segmentWidth > 0 else { return }
                        if dragStartThumbX == nil {
                            dragStartThumbX = snappedX
                        }
                        let startX = dragStartThumbX ?? snappedX
                        let passedThreshold = abs(value.translation.width) > 3
                        if passedThreshold && !isDragging {
                            withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
                                isDragging = true
                            }
                        }

                        if isDragging || passedThreshold {
                            let startRelX = value.startLocation.x - trackPadding
                            let targetX: CGFloat
                            if startRelX >= startX && startRelX <= startX + segmentWidth {
                                targetX = startX + value.translation.width
                            } else {
                                targetX = (value.location.x - trackPadding) - segmentWidth / 2
                            }
                            withAnimation(.interactiveSpring(response: 0.16, dampingFraction: 0.86)) {
                                dragThumbX = min(max(0, targetX), maxThumbX)
                            }
                        }
                    }
                    .onEnded { value in
                        defer {
                            dragStartThumbX = nil
                        }
                        guard segmentWidth > 0 else { return }
                        let wasDragging = isDragging
                        let finalThumbCenterX: CGFloat
                        if wasDragging, let currentDrag = dragThumbX {
                            finalThumbCenterX = currentDrag + segmentWidth / 2
                        } else {
                            finalThumbCenterX = value.location.x - trackPadding
                        }
                        let targetIdx = min(
                            max(Int(floor(finalThumbCenterX / segmentWidth)), 0),
                            count - 1
                        )
                        let targetMode = modes[targetIdx]

                        if !wasDragging && targetMode != displayedMode {
                            triggerClickFlight()
                        }

                        withAnimation(.spring(response: 0.36, dampingFraction: 0.74)) {
                            isDragging = false
                            dragThumbX = nil
                            displayedMode = targetMode
                        }
                        if targetMode != selectedMode {
                            onSelect(targetMode)
                        }
                    }
            )
        }
        .onChange(of: selectedMode) { _, newValue in
            guard !isDragging else { return }
            if newValue != displayedMode {
                triggerClickFlight()
            }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.74)) {
                displayedMode = newValue
            }
        }
    }

    @ViewBuilder
    private func labelsRow(
        width: CGFloat,
        height: CGFloat,
        segmentWidth: CGFloat,
        activePass: Bool
    ) -> some View {
        HStack(spacing: 0) {
            ForEach(modes) { mode in
                let isHovered = !activePass && mode == hoveredMode
                HStack(spacing: compact ? 4 : 6) {
                    if !compact {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 12.5, weight: activePass ? .semibold : .medium))
                    }
                    Text(mode.label(isEn: isEn))
                        .font(.system(size: compact ? 12 : 13.5, weight: activePass ? .bold : .medium))
                }
                .foregroundStyle(labelColor(active: activePass, hovered: isHovered))
                .frame(width: segmentWidth, height: height)
            }
        }
        .padding(.horizontal, trackPadding)
        .frame(width: width, height: height)
    }

    private func triggerClickFlight() {
        transitionResetTask?.cancel()
        withAnimation(.spring(response: 0.20, dampingFraction: 0.78)) {
            isTransitioning = true
        }
        transitionResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                isTransitioning = false
            }
        }
    }

    private func resolvedLensTint(isLifted: Bool) -> Color? {
        if isLifted {
            return nil
        }
        if isConnected {
            return palette.accentMint.opacity(palette.isDark ? 0.22 : 0.16)
        }
        return palette.isDark ? Color.white.opacity(0.08) : nil
    }

    private func labelColor(active: Bool, hovered: Bool) -> Color {
        if active {
            return palette.isDark
                ? Color.white
                : Color(red: 0.078, green: 0.071, blue: 0.063)
        }
        if hovered {
            return palette.textPrimary.opacity(0.88)
        }
        return palette.textSecondary
    }
}
