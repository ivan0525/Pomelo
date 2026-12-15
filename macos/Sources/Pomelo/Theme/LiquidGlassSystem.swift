import AppKit
import SwiftUI

/// Container that groups nearby Liquid Glass controls so macOS 26+ renders unified
/// optical refraction and fluid morphing transitions between glass shapes.
public struct PomeloGlassContainer<Content: View>: View {
    public let spacing: CGFloat
    @ViewBuilder public let content: () -> Content

    public init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    public var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

#if compiler(>=6.2)
@available(macOS 26.0, *)
private extension Glass {
    static func resolved(
        clear: Bool,
        tint: Color?,
        interactive: Bool
    ) -> Glass {
        var glass: Glass = clear ? .clear : .regular
        if let tint {
            glass = glass.tint(clear ? tint.opacity(0.65) : tint)
        }
        return interactive ? glass.interactive(true) : glass
    }
}
#endif

private struct PomeloGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.pomeloPalette) private var palette

    let clear: Bool
    let tint: Color?
    let interactive: Bool
    let shape: S

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !reduceTransparency {
            content
                .glassEffect(
                    .resolved(clear: clear, tint: tint, interactive: interactive),
                    in: shape
                )
        } else {
            fallbackSurface(content)
        }
        #else
        fallbackSurface(content)
        #endif
    }

    @ViewBuilder
    private func fallbackSurface(_ content: Content) -> some View {
        content
            .background {
                if reduceTransparency {
                    shape.fill(palette.bgCard)
                } else {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay {
                            if let tint {
                                shape.fill(tint.opacity(0.14))
                            }
                        }
                }
            }
            .overlay {
                shape.strokeBorder(
                    Color.white.opacity(palette.isDark ? 0.14 : 0.45),
                    lineWidth: 0.8
                )
            }
    }
}

private struct PomeloGlassMorphModifier<ID: Hashable & Sendable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .glassEffectID(id, in: namespace)
                .glassEffectTransition(.matchedGeometry)
        } else {
            content.matchedGeometryEffect(id: id, in: namespace)
        }
        #else
        content.matchedGeometryEffect(id: id, in: namespace)
        #endif
    }
}

private struct PomeloGlassUnionModifier<ID: Hashable & Sendable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content.glassEffectUnion(id: id, namespace: namespace)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private struct PomeloGlassButtonModifier: ViewModifier {
    let prominent: Bool
    let tint: Color?

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            if prominent {
                if let tint {
                    content.buttonStyle(.glassProminent).tint(tint)
                } else {
                    content.buttonStyle(.glassProminent)
                }
            } else {
                if let tint {
                    content.buttonStyle(.glass).tint(tint)
                } else {
                    content.buttonStyle(.glass)
                }
            }
        } else {
            fallbackButton(content)
        }
        #else
        fallbackButton(content)
        #endif
    }

    @ViewBuilder
    private func fallbackButton(_ content: Content) -> some View {
        if prominent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

extension View {
    public func pomeloGlassSurface<S: InsettableShape>(
        clear: Bool = false,
        tint: Color? = nil,
        interactive: Bool = false,
        in shape: S = RoundedRectangle(cornerRadius: 18, style: .continuous)
    ) -> some View {
        modifier(
            PomeloGlassSurfaceModifier(
                clear: clear,
                tint: tint,
                interactive: interactive,
                shape: shape
            )
        )
    }

    public func pomeloGlassCapsule(
        clear: Bool = false,
        tint: Color? = nil,
        interactive: Bool = true
    ) -> some View {
        pomeloGlassSurface(clear: clear, tint: tint, interactive: interactive, in: Capsule())
    }

    public func pomeloGlassMorphID<ID: Hashable & Sendable>(_ id: ID, in namespace: Namespace.ID) -> some View {
        modifier(PomeloGlassMorphModifier(id: id, namespace: namespace))
    }

    public func pomeloGlassUnion<ID: Hashable & Sendable>(id: ID, in namespace: Namespace.ID) -> some View {
        modifier(PomeloGlassUnionModifier(id: id, namespace: namespace))
    }

    public func pomeloGlassButton(prominent: Bool = false, tint: Color? = nil) -> some View {
        modifier(PomeloGlassButtonModifier(prominent: prominent, tint: tint))
    }

    @ViewBuilder
    public func pomeloFloatingScrollbar() -> some View {
        self.background(FloatingScrollbarAnchor())
    }

    @ViewBuilder
    public func pomeloScrollEdgeGlass() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self
                .scrollEdgeEffectStyle(.soft, for: .top)
                .pomeloFloatingScrollbar()
        } else {
            self.pomeloFloatingScrollbar()
        }
        #else
        self.pomeloFloatingScrollbar()
        #endif
    }

    @ViewBuilder
    public func pomeloBackgroundExtension() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self.backgroundExtensionEffect()
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// AppKit helper attached inside SwiftUI scroll views to ensure floating `.overlay`
/// scrollbars with no opaque gutter track even when a mouse is attached or System Settings
/// is set to "Always show scroll bars".
public struct FloatingScrollbarAnchor: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> FloatingScrollbarNSView {
        FloatingScrollbarNSView()
    }

    public func updateNSView(_ nsView: FloatingScrollbarNSView, context: Context) {
        nsView.enforceOverlayScrollbars()
    }

    public static func enforceOverlayRecursively(in rootView: NSView?) {
        guard let rootView else { return }
        if let scroll = rootView as? NSScrollView {
            applyOverlayStyle(to: scroll)
        }
        for subview in rootView.subviews {
            enforceOverlayRecursively(in: subview)
        }
    }

    public static func applyOverlayStyle(to scrollView: NSScrollView) {
        if scrollView.scrollerStyle != .overlay {
            scrollView.scrollerStyle = .overlay
        }
        if !scrollView.autohidesScrollers {
            scrollView.autohidesScrollers = true
        }
        // Leave AppKit-backed NSTableView/NSOutlineView (e.g. sidebar List) backgrounds
        // untouched so we do not disturb native vibrancy/glass backing in Mission Control.
        if scrollView.drawsBackground && !(scrollView.documentView is NSTableView) {
            scrollView.drawsBackground = false
        }
    }
}

public final class FloatingScrollbarNSView: NSView {
    nonisolated(unsafe) private var observer: NSObjectProtocol?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        observer = NotificationCenter.default.addObserver(
            forName: NSScroller.preferredScrollerStyleDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.enforceOverlayScrollbars()
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        enforceOverlayScrollbars()
    }

    public override func layout() {
        super.layout()
        enforceOverlayScrollbars()
    }

    func enforceOverlayScrollbars() {
        if let enclosing = enclosingScrollView {
            FloatingScrollbarAnchor.applyOverlayStyle(to: enclosing)
        }
        if let superview {
            FloatingScrollbarAnchor.enforceOverlayRecursively(in: superview)
        }
    }
}

/// Clean translucent surface card for data content layers (below floating Liquid Glass controls).
public struct PomeloSurfaceCard<Content: View>: View {
    @Environment(\.pomeloPalette) private var palette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public let cornerRadius: CGFloat
    public let padding: CGFloat
    public let highlightedBorderColor: Color?
    @ViewBuilder public let content: () -> Content

    public init(
        cornerRadius: CGFloat = 18,
        padding: CGFloat = 16,
        highlightedBorderColor: Color? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.highlightedBorderColor = highlightedBorderColor
        self.content = content
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .padding(padding)
            .background {
                if reduceTransparency {
                    shape.fill(palette.bgCard)
                } else if palette.isDark {
                    shape
                        .fill(palette.bgCard.opacity(0.88))
                        .overlay {
                            shape.strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.08),
                                        Color.white.opacity(0.02),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.7
                            )
                        }
                } else {
                    shape
                        .fill(.thinMaterial)
                        .overlay {
                            shape.fill(Color.white.opacity(0.76))
                        }
                }
            }
            .overlay {
                shape.strokeBorder(
                    highlightedBorderColor ?? palette.borderSubtle,
                    lineWidth: highlightedBorderColor != nil ? 1.4 : 0.85
                )
            }
            .shadow(
                color: Color.black.opacity(palette.isDark ? 0.28 : 0.045),
                radius: palette.isDark ? 14 : 10,
                x: 0,
                y: 4
            )
    }
}
