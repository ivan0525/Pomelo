import PomeloCoreKit
import SwiftUI

/// Smooth, spring-animated, mouse-draggable macOS 26+ Liquid Glass segmented control
/// for switching routing modes (`Rule` / `Global` / `Direct`).
///
/// Mirrors Apple's native Liquid Glass interaction model:
/// - At rest, a clean `.regular` Liquid Glass pill sits behind razor-sharp labels so
///   the active selection is immediately legible with no bevel distortion.
/// - On press, drag, or click-flight, the resting pill melts away (`Glass.identity`)
///   and an enlarged, crystal-clear `.clear.interactive()` Liquid Glass lens floats
///   *in front of* the labels and track rims, so macOS's native GPU refraction shader
///   bends and magnifies the icons, glyphs, subtle dividers, and track edges in real time.
public struct PomeloLiquidModeControl: View {
    @Environment(\.pomeloPalette) private var palette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public let selectedMode: ProxyMode
    public let isConnected: Bool
    public let isEn: Bool
    public let compact: Bool
    public let onSelect: (ProxyMode) -> Void

    @State private var displayedMode: ProxyMode
    @State private var dragThumbX: CGFloat? = nil
    @State private var dragStartThumbX: CGFloat? = nil
    @State private var dragVelocityX: CGFloat = 0
    @State private var isPressed: Bool = false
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
            let currentThumbX = dragThumbX ?? snappedX
            let edgeOvershoot: CGFloat = currentThumbX < 0
                ? -currentThumbX
                : (currentThumbX > maxThumbX ? currentThumbX - maxThumbX : 0)

            let isLifted = isPressed || isDragging || isTransitioning
            let speedStretch = isDragging ? min(abs(dragVelocityX) / 2200, 0.14) : 0
            let edgeStretch = isDragging ? min(edgeOvershoot / 22, 0.10) : 0
            let stretch = min(speedStretch + edgeStretch, 0.18)

            let baseLiftedWidth = segmentWidth + (compact ? 10 : 14)
            let baseLiftedHeight = thumbHeight + (compact ? 12 : 16)
            let lensWidth = isLifted ? baseLiftedWidth * (1 + stretch) : segmentWidth
            let lensHeight = isLifted ? baseLiftedHeight * (1 - stretch * 0.36) : thumbHeight

            let thumbCenterX = trackPadding + currentThumbX + segmentWidth / 2
            let thumbCenterY = geo.size.height / 2
            let lensOriginX = thumbCenterX - lensWidth / 2
            let lensOriginY = thumbCenterY - lensHeight / 2
            let anchorX = geo.size.width > 0 ? min(max(thumbCenterX / geo.size.width, 0), 1) : 0.5
            let lensMagnification: CGFloat = (isLifted && !reduceTransparency) ? 1.06 : 1.0

            ZStack(alignment: .topLeading) {
                // Layer 1: Recessed translucent capsule track with subtle inner rim and
                // delicate dividers so the overhanging clear glass lens visibly refracts them.
                recessedTrack(
                    width: geo.size.width,
                    height: geo.size.height,
                    segmentWidth: segmentWidth,
                    selectedIndex: selectedIndex,
                    isLifted: isLifted
                )
                .allowsHitTesting(false)

                // Layer 2: Resting active pill (behind labels so idle typography stays razor-sharp).
                restingPill(
                    width: lensWidth,
                    height: lensHeight,
                    isLifted: isLifted
                )
                .offset(x: lensOriginX, y: lensOriginY)
                .allowsHitTesting(!isLifted)

                // Layer 3: Labels row (always strictly BEHIND the lifted `.clear` glass lens).
                // Inactive labels are masked out only where the radially-magnified bright
                // active pass overlaps, preventing double-text ghosting while leaving full
                // contrast glyphs underneath Layer 4 for real GPU optical refraction.
                ZStack(alignment: .topLeading) {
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
                                .frame(width: lensWidth, height: lensHeight)
                                .offset(x: lensOriginX, y: lensOriginY)
                                .blendMode(.destinationOut)
                        }
                        .compositingGroup()
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    }

                    labelsRow(
                        width: geo.size.width,
                        height: geo.size.height,
                        segmentWidth: segmentWidth,
                        activePass: true
                    )
                    .scaleEffect(
                        x: lensMagnification,
                        y: lensMagnification,
                        anchor: UnitPoint(x: anchorX, y: 0.5)
                    )
                    .mask {
                        ZStack(alignment: .topLeading) {
                            Capsule()
                                .frame(width: lensWidth, height: lensHeight)
                                .offset(x: lensOriginX, y: lensOriginY)
                        }
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    }
                }
                .allowsHitTesting(false)

                // Layer 4: Lifted crystal-clear refractive Liquid Glass lens floating in front
                // of labels and track edges (no manual stroke border flattening the native rim).
                if !reduceTransparency {
                    liftedGlassLens(
                        width: lensWidth,
                        height: lensHeight,
                        isLifted: isLifted
                    )
                    .offset(x: lensOriginX, y: lensOriginY)
                    .allowsHitTesting(isLifted)
                }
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
                        if !isPressed {
                            transitionResetTask?.cancel()
                            withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                                isPressed = true
                            }
                        }

                        let startX = dragStartThumbX ?? snappedX
                        let passedThreshold = abs(value.translation.width) > 3
                        if passedThreshold && !isDragging {
                            withAnimation(.spring(response: 0.20, dampingFraction: 0.72)) {
                                isDragging = true
                            }
                        }

                        if isDragging || passedThreshold {
                            let startRelX = value.startLocation.x - trackPadding
                            let rawX: CGFloat
                            if startRelX >= startX && startRelX <= startX + segmentWidth {
                                rawX = startX + value.translation.width
                            } else {
                                rawX = (value.location.x - trackPadding) - segmentWidth / 2
                            }
                            let dampedX = rubberBand(rawX, max: maxThumbX)
                            let clampedVx = min(max(value.velocity.width, -2400), 2400)
                            withAnimation(.interactiveSpring(response: 0.15, dampingFraction: 0.82)) {
                                dragThumbX = dampedX
                                dragVelocityX = clampedVx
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

                        withAnimation(.spring(response: 0.38, dampingFraction: 0.70)) {
                            isPressed = false
                            isDragging = false
                            dragThumbX = nil
                            dragVelocityX = 0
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
            withAnimation(.spring(response: 0.38, dampingFraction: 0.70)) {
                displayedMode = newValue
            }
        }
        .onDisappear {
            transitionResetTask?.cancel()
            transitionResetTask = nil
        }
    }

    @ViewBuilder
    private func recessedTrack(
        width: CGFloat,
        height: CGFloat,
        segmentWidth: CGFloat,
        selectedIndex: Int,
        isLifted: Bool
    ) -> some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(
                    palette.isDark
                        ? Color.black.opacity(0.32)
                        : Color.black.opacity(0.055)
                )
                .overlay {
                    Capsule()
                        .strokeBorder(
                            LinearGradient(
                                colors: palette.isDark
                                    ? [Color.white.opacity(0.18), Color.white.opacity(0.08)]
                                    : [Color.black.opacity(0.10), Color.white.opacity(0.65)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.9
                        )
                }

            if modes.count > 1 && segmentWidth > 0 {
                ForEach(1..<modes.count, id: \.self) { idx in
                    let adjacentToRest = !isLifted && (idx == selectedIndex || idx == selectedIndex + 1)
                    Capsule()
                        .fill(
                            palette.isDark
                                ? Color.white.opacity(0.16)
                                : Color.black.opacity(0.12)
                        )
                        .frame(width: 1, height: compact ? 12 : 16)
                        .opacity(adjacentToRest ? 0 : 1)
                        .offset(x: trackPadding + segmentWidth * CGFloat(idx) - 0.5)
                }
            }
        }
        .frame(width: width, height: height)
    }

    @ViewBuilder
    private func restingPill(width: CGFloat, height: CGFloat, isLifted: Bool) -> some View {
        let tint: Color? = isConnected
            ? palette.accentMint.opacity(palette.isDark ? 0.28 : 0.20)
            : nil

        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !reduceTransparency {
            let activeGlass: Glass = {
                var g: Glass = .regular
                if let tint {
                    g = g.tint(tint)
                }
                return g.interactive(true)
            }()
            Color.clear
                .frame(width: width, height: height)
                .glassEffect(isLifted ? .identity : activeGlass, in: Capsule())
        } else {
            fallbackRestingPill(width: width, height: height, tint: tint, isLifted: isLifted)
        }
        #else
        fallbackRestingPill(width: width, height: height, tint: tint, isLifted: isLifted)
        #endif
    }

    @ViewBuilder
    private func fallbackRestingPill(width: CGFloat, height: CGFloat, tint: Color?, isLifted: Bool) -> some View {
        Capsule()
            .fill(
                reduceTransparency
                    ? AnyShapeStyle(tint ?? palette.bgCard)
                    : AnyShapeStyle(.ultraThinMaterial)
            )
            .overlay {
                if let tint, !reduceTransparency {
                    Capsule().fill(tint.opacity(0.45))
                }
            }
            .overlay {
                Capsule()
                    .strokeBorder(
                        Color.white.opacity(palette.isDark ? 0.16 : 0.55),
                        lineWidth: 0.8
                    )
            }
            .frame(width: width, height: height)
            .opacity(isLifted && !reduceTransparency ? 0 : 1)
    }

    @ViewBuilder
    private func liftedGlassLens(width: CGFloat, height: CGFloat, isLifted: Bool) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            Color.clear
                .frame(width: width, height: height)
                .glassEffect(isLifted ? .clear.interactive() : .identity, in: Capsule())
        } else {
            fallbackLiftedLens(width: width, height: height, isLifted: isLifted)
        }
        #else
        fallbackLiftedLens(width: width, height: height, isLifted: isLifted)
        #endif
    }

    @ViewBuilder
    private func fallbackLiftedLens(width: CGFloat, height: CGFloat, isLifted: Bool) -> some View {
        Capsule()
            .fill(Color.white.opacity(palette.isDark ? 0.10 : 0.28))
            .overlay {
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(palette.isDark ? 0.55 : 0.92),
                                Color.white.opacity(palette.isDark ? 0.12 : 0.25),
                                Color.white.opacity(palette.isDark ? 0.30 : 0.65),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
            }
            .frame(width: width, height: height)
            .opacity(isLifted ? 1 : 0)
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

    private func rubberBand(_ value: CGFloat, max maxValue: CGFloat) -> CGFloat {
        if value < 0 {
            let d = -value
            return -(d / (1 + d / 32)) * 0.42
        }
        if value > maxValue {
            let d = value - maxValue
            return maxValue + (d / (1 + d / 32)) * 0.42
        }
        return value
    }

    private func triggerClickFlight() {
        transitionResetTask?.cancel()
        withAnimation(.spring(response: 0.20, dampingFraction: 0.72)) {
            isTransitioning = true
        }
        transitionResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.74)) {
                isTransitioning = false
            }
        }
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
