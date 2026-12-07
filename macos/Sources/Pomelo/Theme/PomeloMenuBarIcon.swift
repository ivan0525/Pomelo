import AppKit
import PomeloCoreKit

/// Renders crisp, macOS menu-bar template (`isTemplate = true`) icons based on Pomelo's
/// signature pomelo-with-leaf-and-bolt silhouette for each connection state.
@MainActor
public enum PomeloMenuBarIcon {
    private static var cache: [VpnStatus: NSImage] = [:]

    public static func image(for status: VpnStatus) -> NSImage {
        if let cached = cache[status] {
            return cached
        }
        let img = render(status: status)
        cache[status] = img
        return img
    }

    private static func render(status: VpnStatus) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let scale = size.width / 24.0
            ctx.scaleBy(x: scale, y: scale)
            // Shift down slightly so top leaf + round pomelo body sit optically centered in the 18pt bar
            ctx.translateBy(x: 0, y: 0.85)

            let leaf = leafPath()
            let outerCenter = CGPoint(x: 12.0, y: 13.0)
            let outerRect = CGRect(
                x: outerCenter.x - 7.8,
                y: outerCenter.y - 7.8,
                width: 15.6,
                height: 15.6
            )

            switch status {
            case .connected:
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.addPath(leaf)
                ctx.fillPath()

                let bodyWithCutout = CGMutablePath()
                bodyWithCutout.addEllipse(in: outerRect)
                bodyWithCutout.addPath(boltPath())
                ctx.addPath(bodyWithCutout)
                ctx.fillPath(using: .evenOdd)

            case .disconnected:
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.addPath(leaf)
                ctx.fillPath()

                ctx.addPath(hollowRingPath(outerRect: outerRect, innerRadius: 5.7, center: outerCenter))
                ctx.fillPath(using: .evenOdd)

                ctx.addPath(boltPath())
                ctx.fillPath()

            case .connecting, .disconnecting:
                ctx.setFillColor(NSColor.black.withAlphaComponent(0.85).cgColor)
                ctx.addPath(leaf)
                ctx.fillPath()

                ctx.addPath(hollowRingPath(outerRect: outerRect, innerRadius: 5.7, center: outerCenter))
                ctx.fillPath(using: .evenOdd)

                ctx.setFillColor(NSColor.black.withAlphaComponent(0.40).cgColor)
                ctx.addPath(boltPath())
                ctx.fillPath()

            case .error:
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.addPath(leaf)
                ctx.fillPath()

                ctx.addPath(hollowRingPath(outerRect: outerRect, innerRadius: 5.7, center: outerCenter))
                ctx.fillPath(using: .evenOdd)

                // Centered exclamation mark inside ring
                let stem = CGPath(
                    roundedRect: CGRect(x: 11.15, y: 8.9, width: 1.7, height: 5.0),
                    cornerWidth: 0.85,
                    cornerHeight: 0.85,
                    transform: nil
                )
                let dot = CGPath(
                    ellipseIn: CGRect(x: 11.05, y: 15.1, width: 1.9, height: 1.9),
                    transform: nil
                )
                ctx.addPath(stem)
                ctx.addPath(dot)
                ctx.fillPath()
            }

            return true
        }
        image.isTemplate = true
        return image
    }

    private static func leafPath() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 12.2, y: 4.55))
        p.addCurve(
            to: CGPoint(x: 17.8, y: 1.95),
            control1: CGPoint(x: 12.4, y: 1.95),
            control2: CGPoint(x: 15.6, y: 0.85)
        )
        p.addCurve(
            to: CGPoint(x: 12.2, y: 4.55),
            control1: CGPoint(x: 16.9, y: 4.25),
            control2: CGPoint(x: 14.3, y: 4.95)
        )
        p.closeSubpath()
        return p
    }

    private static func hollowRingPath(outerRect: CGRect, innerRadius: CGFloat, center: CGPoint) -> CGPath {
        let p = CGMutablePath()
        p.addEllipse(in: outerRect)
        let innerRect = CGRect(
            x: center.x - innerRadius,
            y: center.y - innerRadius,
            width: innerRadius * 2,
            height: innerRadius * 2
        )
        p.addEllipse(in: innerRect)
        return p
    }

    private static func boltPath() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 13.2, y: 8.4))
        p.addLine(to: CGPoint(x: 9.2, y: 13.6))
        p.addLine(to: CGPoint(x: 11.9, y: 13.6))
        p.addLine(to: CGPoint(x: 10.8, y: 17.6))
        p.addLine(to: CGPoint(x: 14.8, y: 12.4))
        p.addLine(to: CGPoint(x: 12.1, y: 12.4))
        p.closeSubpath()
        return p
    }
}
