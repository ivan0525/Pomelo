#!/usr/bin/env swift
import AppKit
import CoreGraphics
import CoreText
import Foundation

// MARK: - CLI Parsing

let args = CommandLine.arguments
if args.count >= 4, args[1] == "--set-file-icon" {
    let icnsPath = args[2]
    let targetPath = args[3]
    guard let icon = NSImage(contentsOfFile: icnsPath) else {
        fputs("Error: failed to load icon at \(icnsPath)\n", stderr)
        exit(1)
    }
    let ok = NSWorkspace.shared.setIcon(icon, forFile: targetPath, options: [])
    if !ok {
        fputs("Warning: NSWorkspace.setIcon returned false for \(targetPath)\n", stderr)
        exit(1)
    }
    exit(0)
}

var sourceIconPath = ""
var version = "1.0.0"
var outDir = ""

var idx = 1
while idx < args.count {
    switch args[idx] {
    case "--source-icon":
        idx += 1
        if idx < args.count { sourceIconPath = args[idx] }
    case "--version":
        idx += 1
        if idx < args.count { version = args[idx] }
    case "--out-dir":
        idx += 1
        if idx < args.count { outDir = args[idx] }
    default:
        break
    }
    idx += 1
}

guard !sourceIconPath.isEmpty, !outDir.isEmpty else {
    fputs(
        """
        Usage:
          generate_dmg_assets.swift --source-icon <png> --version <ver> --out-dir <dir>
          generate_dmg_assets.swift --set-file-icon <icns> <target-file>
        \n
        """,
        stderr
    )
    exit(2)
}

guard let sourceImage = NSImage(contentsOfFile: sourceIconPath) else {
    fputs("Error: could not read source icon at \(sourceIconPath)\n", stderr)
    exit(1)
}

try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

// MARK: - Helpers

func makeBitmap(pixelsWide: Int, pixelsHigh: Int, logicalSize: NSSize) -> NSBitmapImageRep {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelsWide,
        pixelsHigh: pixelsHigh,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        fputs("Error: unable to allocate bitmap rep\n", stderr)
        exit(1)
    }
    rep.size = logicalSize
    return rep
}

func savePNG(_ rep: NSBitmapImageRep, to path: String) {
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fputs("Error: unable to encode PNG at \(path)\n", stderr)
        exit(1)
    }
    do {
        try data.write(to: URL(fileURLWithPath: path))
    } catch {
        fputs("Error writing \(path): \(error)\n", stderr)
        exit(1)
    }
}

/// Smooth Apple-style squircle approximation using CGPath continuous corner bezier.
func squirclePath(in rect: CGRect, cornerRadius r: CGFloat) -> CGPath {
    let minX = rect.minX
    let minY = rect.minY
    let maxX = rect.maxX
    let maxY = rect.maxY

    // Slightly extended control handles produce the characteristic continuous curvature
    let c = r * 1.22
    let k = r * 0.55

    let path = CGMutablePath()
    path.move(to: CGPoint(x: minX + c, y: maxY))
    path.addLine(to: CGPoint(x: maxX - c, y: maxY))
    path.addCurve(
        to: CGPoint(x: maxX, y: maxY - c),
        control1: CGPoint(x: maxX - k, y: maxY),
        control2: CGPoint(x: maxX, y: maxY - k)
    )
    path.addLine(to: CGPoint(x: maxX, y: minY + c))
    path.addCurve(
        to: CGPoint(x: maxX - c, y: minY),
        control1: CGPoint(x: maxX, y: minY + k),
        control2: CGPoint(x: maxX - k, y: minY)
    )
    path.addLine(to: CGPoint(x: minX + c, y: minY))
    path.addCurve(
        to: CGPoint(x: minX, y: minY + c),
        control1: CGPoint(x: minX + k, y: minY),
        control2: CGPoint(x: minX, y: minY + k)
    )
    path.addLine(to: CGPoint(x: minX, y: maxY - c))
    path.addCurve(
        to: CGPoint(x: minX + c, y: maxY),
        control1: CGPoint(x: minX, y: maxY - k),
        control2: CGPoint(x: minX + k, y: maxY)
    )
    path.closeSubpath()
    return path
}

func makeCGGradient(colors: [NSColor], locations: [CGFloat]) -> CGGradient? {
    let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let cgColors = colors.map { ($0.usingColorSpace(.sRGB) ?? $0).cgColor } as CFArray
    return CGGradient(colorsSpace: cs, colors: cgColors, locations: locations)
}

func drawSourceArtwork(_ image: NSImage, in ctx: CGContext, rect: CGRect) {
    NSGraphicsContext.saveGraphicsState()
    let gctx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.current = gctx
    image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
    NSGraphicsContext.restoreGraphicsState()
}

// MARK: - 1. macOS HIG Squircle AppIcon (1024x1024)

func generateMacAppIcon(source: NSImage, outPath: String) {
    let size = 1024
    let rep = makeBitmap(
        pixelsWide: size,
        pixelsHigh: size,
        logicalSize: NSSize(width: size, height: size)
    )
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { exit(1) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = squirclePath(in: iconRect, cornerRadius: 174)

    // Dock-style grounded drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -14),
        blur: 28,
        color: NSColor(calibratedWhite: 0, alpha: 0.28).cgColor
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.77, blue: 0.44, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip source artwork cleanly into macOS squircle
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    drawSourceArtwork(source, in: ctx, rect: iconRect)

    // Subtle upper studio sheen for macOS material depth
    if let sheen = makeCGGradient(
        colors: [
            NSColor.white.withAlphaComponent(0.22),
            NSColor.white.withAlphaComponent(0.05),
            NSColor.clear,
        ],
        locations: [0.0, 0.26, 0.58]
    ) {
        ctx.drawLinearGradient(
            sheen,
            start: CGPoint(x: 512, y: iconRect.maxY),
            end: CGPoint(x: 512, y: iconRect.minY),
            options: []
        )
    }

    // Soft bottom vignette for contrast
    if let bottomShade = makeCGGradient(
        colors: [
            NSColor.black.withAlphaComponent(0.08),
            NSColor.clear,
        ],
        locations: [0.0, 0.25]
    ) {
        ctx.drawLinearGradient(
            bottomShade,
            start: CGPoint(x: 512, y: iconRect.minY),
            end: CGPoint(x: 512, y: iconRect.maxY),
            options: []
        )
    }

    // Crisp 2px inner glass rim highlight
    ctx.addPath(tilePath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.38).cgColor)
    ctx.setLineWidth(3.0)
    ctx.strokePath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    savePNG(rep, to: outPath)
}

// MARK: - 2. Custom Mounted Disk VolumeIcon (1024x1024)

func generateVolumeIcon(source: NSImage, outPath: String) {
    let size = 1024
    let rep = makeBitmap(
        pixelsWide: size,
        pixelsHigh: size,
        logicalSize: NSSize(width: size, height: size)
    )
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { exit(1) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // Drive base silhouette (standard Apple-style external aluminum disk proportions)
    let chassisRect = CGRect(x: 112, y: 120, width: 800, height: 740)
    let chassisPath = squirclePath(in: chassisRect, cornerRadius: 120)

    // Grounded surface shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -18),
        blur: 32,
        color: NSColor(calibratedWhite: 0, alpha: 0.30).cgColor
    )
    ctx.addPath(chassisPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.62, green: 0.65, blue: 0.70, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Anodized lower front edge / thickness lip
    ctx.saveGState()
    ctx.addPath(chassisPath)
    ctx.clip()
    if let sideMetal = makeCGGradient(
        colors: [
            NSColor(calibratedRed: 0.48, green: 0.51, blue: 0.56, alpha: 1.0),
            NSColor(calibratedRed: 0.78, green: 0.81, blue: 0.85, alpha: 1.0),
            NSColor(calibratedRed: 0.62, green: 0.65, blue: 0.70, alpha: 1.0),
            NSColor(calibratedRed: 0.45, green: 0.48, blue: 0.53, alpha: 1.0),
        ],
        locations: [0.0, 0.25, 0.75, 1.0]
    ) {
        ctx.drawLinearGradient(
            sideMetal,
            start: CGPoint(x: chassisRect.minX, y: chassisRect.minY),
            end: CGPoint(x: chassisRect.maxX, y: chassisRect.minY),
            options: []
        )
    }

    // Front recessed drive slot & mounted emerald status LED
    let slotRect = CGRect(x: 244, y: 158, width: 472, height: 26)
    let slotPath = CGPath(roundedRect: slotRect, cornerWidth: 13, cornerHeight: 13, transform: nil)
    ctx.addPath(slotPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.22, alpha: 1.0).cgColor)
    ctx.fillPath()

    // LED glow + dot on lower-right front lip
    let ledCenter = CGPoint(x: 756, y: 171)
    ctx.saveGState()
    ctx.setShadow(
        offset: .zero,
        blur: 14,
        color: NSColor(calibratedRed: 0.357, green: 0.780, blue: 0.580, alpha: 0.90).cgColor
    )
    ctx.setFillColor(NSColor(calibratedRed: 0.365, green: 0.820, blue: 0.610, alpha: 1.0).cgColor)
    ctx.fillEllipse(in: CGRect(x: ledCenter.x - 10, y: ledCenter.y - 10, width: 20, height: 20))
    ctx.restoreGState()
    ctx.restoreGState()

    // Upper brushed silver top deck (sits cleanly above front metallic lip)
    let deckRect = CGRect(x: 112, y: 218, width: 800, height: 676)
    let deckPath = squirclePath(in: deckRect, cornerRadius: 116)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -6),
        blur: 10,
        color: NSColor(calibratedWhite: 0, alpha: 0.18).cgColor
    )
    ctx.addPath(deckPath)
    ctx.setFillColor(NSColor(calibratedWhite: 0.92, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(deckPath)
    ctx.clip()
    if let deckGrad = makeCGGradient(
        colors: [
            NSColor(calibratedRed: 0.86, green: 0.88, blue: 0.92, alpha: 1.0),
            NSColor(calibratedRed: 0.95, green: 0.96, blue: 0.98, alpha: 1.0),
            NSColor(calibratedRed: 0.99, green: 0.99, blue: 1.00, alpha: 1.0),
        ],
        locations: [0.0, 0.55, 1.0]
    ) {
        ctx.drawLinearGradient(
            deckGrad,
            start: CGPoint(x: 512, y: deckRect.minY),
            end: CGPoint(x: 512, y: deckRect.maxY),
            options: []
        )
    }

    // Subtle warm Pomelo ambient wash behind the center emblem
    if let warmGlow = makeCGGradient(
        colors: [
            NSColor(calibratedRed: 0.96, green: 0.74, blue: 0.40, alpha: 0.20),
            NSColor.clear,
        ],
        locations: [0.0, 1.0]
    ) {
        ctx.drawRadialGradient(
            warmGlow,
            startCenter: CGPoint(x: 512, y: 558),
            startRadius: 20,
            endCenter: CGPoint(x: 512, y: 558),
            endRadius: 340,
            options: []
        )
    }

    // Crisp rim highlight on aluminum deck
    ctx.addPath(deckPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.75).cgColor)
    ctx.setLineWidth(4)
    ctx.strokePath()
    ctx.restoreGState()

    // Prominent embossed Pomelo App emblem badged in the center of the drive deck
    let badgeSize: CGFloat = 416
    let badgeRect = CGRect(
        x: 512 - badgeSize / 2,
        y: 556 - badgeSize / 2,
        width: badgeSize,
        height: badgeSize
    )
    let badgePath = squirclePath(in: badgeRect, cornerRadius: 92)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -10),
        blur: 22,
        color: NSColor(calibratedRed: 0.10, green: 0.08, blue: 0.04, alpha: 0.24).cgColor
    )
    ctx.addPath(badgePath)
    ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.77, blue: 0.44, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(badgePath)
    ctx.clip()
    drawSourceArtwork(source, in: ctx, rect: badgeRect)

    if let badgeSheen = makeCGGradient(
        colors: [
            NSColor.white.withAlphaComponent(0.24),
            NSColor.clear,
        ],
        locations: [0.0, 0.55]
    ) {
        ctx.drawLinearGradient(
            badgeSheen,
            start: CGPoint(x: 512, y: badgeRect.maxY),
            end: CGPoint(x: 512, y: badgeRect.minY),
            options: []
        )
    }

    ctx.addPath(badgePath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.45).cgColor)
    ctx.setLineWidth(2.5)
    ctx.strokePath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    savePNG(rep, to: outPath)
}

// MARK: - 3. Retina DMG Installer Window Background (660x420 @1x & @2x)

func drawCenteredText(
    _ text: String,
    font: NSFont,
    color: NSColor,
    centerX: CGFloat,
    y: CGFloat
) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
    ]
    let str = NSAttributedString(string: text, attributes: attrs)
    let sz = str.size()
    str.draw(at: NSPoint(x: centerX - sz.width / 2.0, y: y))
}

func generateBackgroundPNG(
    source: NSImage,
    version: String,
    scale: Int,
    outPath: String
) {
    let w = 660
    let h = 420
    let pxW = w * scale
    let pxH = h * scale
    let rep = makeBitmap(
        pixelsWide: pxW,
        pixelsHigh: pxH,
        logicalSize: NSSize(width: w, height: h)
    )
    guard let baseCtx = NSGraphicsContext(bitmapImageRep: rep) else { exit(1) }

    // Configure top-down flipped logical coordinate space (660 x 420) matching Finder icon positions.
    // Note: NSGraphicsContext(bitmapImageRep:) already scales its CTM by pixelsWide/logicalSize.
    let cg = baseCtx.cgContext
    cg.saveGState()
    cg.translateBy(x: 0, y: CGFloat(h))
    cg.scaleBy(x: 1, y: -1)
    let flippedCtx = NSGraphicsContext(cgContext: cg, flipped: true)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = flippedCtx

    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)

    // Clean macOS studio backdrop
    let canvasRect = CGRect(x: 0, y: 0, width: w, height: h)
    if let bgGrad = makeCGGradient(
        colors: [
            NSColor(calibratedRed: 0.973, green: 0.978, blue: 0.990, alpha: 1.0), // #F8F9FC
            NSColor(calibratedRed: 0.937, green: 0.949, blue: 0.973, alpha: 1.0), // #EFF2F8
        ],
        locations: [0.0, 1.0]
    ) {
        cg.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: 330, y: 0),
            end: CGPoint(x: 330, y: CGFloat(h)),
            options: []
        )
    }

    // Subtle soft accent glow near top center
    if let glow = makeCGGradient(
        colors: [
            NSColor(calibratedRed: 0.22, green: 0.50, blue: 0.96, alpha: 0.08),
            NSColor.clear,
        ],
        locations: [0.0, 1.0]
    ) {
        cg.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: 330, y: 58),
            startRadius: 0,
            endCenter: CGPoint(x: 330, y: 58),
            endRadius: 360,
            options: []
        )
    }

    // Subtle warm Pomelo glow behind the left app slot
    if let warmSpot = makeCGGradient(
        colors: [
            NSColor(calibratedRed: 0.957, green: 0.722, blue: 0.376, alpha: 0.12),
            NSColor.clear,
        ],
        locations: [0.0, 1.0]
    ) {
        cg.drawRadialGradient(
            warmSpot,
            startCenter: CGPoint(x: 172, y: 210),
            startRadius: 0,
            endCenter: CGPoint(x: 172, y: 210),
            endRadius: 145,
            options: []
        )
    }

    // Header: Title + version badge + subtitle
    let titleText = "Pomelo"
    let titleFont = NSFont.systemFont(ofSize: 25, weight: .bold)
    let titleColor = NSColor(calibratedRed: 0.094, green: 0.102, blue: 0.125, alpha: 1.0)
    let titleAttr = NSAttributedString(string: titleText, attributes: [.font: titleFont, .foregroundColor: titleColor])
    let titleSz = titleAttr.size()

    let pillText = "v\(version)"
    let pillFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold)
    let pillColor = NSColor(calibratedRed: 0.145, green: 0.388, blue: 0.922, alpha: 1.0)
    let pillAttr = NSAttributedString(string: pillText, attributes: [.font: pillFont, .foregroundColor: pillColor])
    let pillTextSz = pillAttr.size()
    let pillW = pillTextSz.width + 16
    let pillH: CGFloat = 21
    let gap: CGFloat = 9
    let totalHeaderW = titleSz.width + gap + pillW
    let headerStartX = (CGFloat(w) - totalHeaderW) / 2.0

    titleAttr.draw(at: NSPoint(x: headerStartX, y: 28))

    let pillRect = CGRect(
        x: headerStartX + titleSz.width + gap,
        y: 28 + (titleSz.height - pillH) / 2.0 + 1,
        width: pillW,
        height: pillH
    )
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2.0, cornerHeight: pillH / 2.0, transform: nil)
    cg.addPath(pillPath)
    cg.setFillColor(NSColor(calibratedRed: 0.22, green: 0.50, blue: 0.96, alpha: 0.12).cgColor)
    cg.fillPath()
    cg.addPath(pillPath)
    cg.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.50, blue: 0.96, alpha: 0.26).cgColor)
    cg.setLineWidth(1.0)
    cg.strokePath()
    pillAttr.draw(at: NSPoint(x: pillRect.minX + 8, y: pillRect.minY + (pillH - pillTextSz.height) / 2.0 - 0.5))

    drawCenteredText(
        "macOS 原生网络代理客户端 · 安装向导",
        font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
        color: NSColor(calibratedRed: 0.35, green: 0.38, blue: 0.45, alpha: 1.0),
        centerX: 330,
        y: 66
    )

    // Left & right drop-zone cards aligned precisely around Finder icons at (172, 206) and (488, 206)
    let cardW: CGFloat = 176
    let cardH: CGFloat = 178
    let cardY: CGFloat = 128
    let leftCardRect = CGRect(x: 172 - cardW / 2, y: cardY, width: cardW, height: cardH)
    let rightCardRect = CGRect(x: 488 - cardW / 2, y: cardY, width: cardW, height: cardH)

    for (idx, cardRect) in [leftCardRect, rightCardRect].enumerated() {
        let cardPath = CGPath(roundedRect: cardRect, cornerWidth: 22, cornerHeight: 22, transform: nil)

        cg.saveGState()
        cg.setShadow(
            offset: CGSize(width: 0, height: 6),
            blur: 16,
            color: NSColor(calibratedRed: 0.10, green: 0.14, blue: 0.24, alpha: 0.06).cgColor
        )
        cg.addPath(cardPath)
        cg.setFillColor(NSColor.white.withAlphaComponent(idx == 0 ? 0.78 : 0.62).cgColor)
        cg.fillPath()
        cg.restoreGState()

        cg.saveGState()
        cg.addPath(cardPath)
        if idx == 1 {
            cg.setLineDash(phase: 0, lengths: [6, 5])
            cg.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.50, blue: 0.96, alpha: 0.40).cgColor)
            cg.setLineWidth(1.5)
        } else {
            cg.setStrokeColor(NSColor.black.withAlphaComponent(0.07).cgColor)
            cg.setLineWidth(1.0)
        }
        cg.strokePath()
        cg.restoreGState()
    }

    // Center drag-direction chevron arrow at y = 206 between x = 282 and x = 378
    let arrowY: CGFloat = 206
    let pillTrack = CGPath(
        roundedRect: CGRect(x: 288, y: arrowY - 19, width: 84, height: 38),
        cornerWidth: 19,
        cornerHeight: 19,
        transform: nil
    )
    cg.saveGState()
    cg.setShadow(
        offset: CGSize(width: 0, height: 4),
        blur: 10,
        color: NSColor(calibratedRed: 0.145, green: 0.388, blue: 0.922, alpha: 0.14).cgColor
    )
    cg.addPath(pillTrack)
    cg.setFillColor(NSColor.white.withAlphaComponent(0.86).cgColor)
    cg.fillPath()
    cg.restoreGState()

    cg.addPath(pillTrack)
    cg.setStrokeColor(NSColor(calibratedRed: 0.22, green: 0.50, blue: 0.96, alpha: 0.22).cgColor)
    cg.setLineWidth(1.0)
    cg.strokePath()

    // Crisp vector arrow inside pill
    cg.saveGState()
    cg.setStrokeColor(NSColor(calibratedRed: 0.145, green: 0.388, blue: 0.922, alpha: 1.0).cgColor)
    cg.setLineWidth(2.6)
    cg.setLineCap(.round)
    cg.setLineJoin(.round)
    cg.move(to: CGPoint(x: 310, y: arrowY))
    cg.addLine(to: CGPoint(x: 349, y: arrowY))
    cg.move(to: CGPoint(x: 339, y: arrowY - 9))
    cg.addLine(to: CGPoint(x: 349, y: arrowY))
    cg.addLine(to: CGPoint(x: 339, y: arrowY + 9))
    cg.strokePath()
    cg.restoreGState()

    // Bottom instruction card
    let guideRect = CGRect(x: 118, y: 330, width: 424, height: 58)
    let guidePath = CGPath(roundedRect: guideRect, cornerWidth: 16, cornerHeight: 16, transform: nil)
    cg.addPath(guidePath)
    cg.setFillColor(NSColor.white.withAlphaComponent(0.72).cgColor)
    cg.fillPath()
    cg.addPath(guidePath)
    cg.setStrokeColor(NSColor.black.withAlphaComponent(0.06).cgColor)
    cg.setLineWidth(1.0)
    cg.strokePath()

    drawCenteredText(
        "将左侧 Pomelo 图标拖入右侧「应用程序」文件夹即可完成安装",
        font: NSFont.systemFont(ofSize: 13, weight: .semibold),
        color: NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.18, alpha: 1.0),
        centerX: 330,
        y: 341
    )
    drawCenteredText(
        "Drag Pomelo into the Applications folder to install",
        font: NSFont.systemFont(ofSize: 11, weight: .regular),
        color: NSColor(calibratedRed: 0.42, green: 0.45, blue: 0.52, alpha: 1.0),
        centerX: 330,
        y: 363
    )

    // Keep source param non-unused
    _ = canvasRect
    _ = source

    NSGraphicsContext.restoreGraphicsState()
    cg.restoreGState()
    savePNG(rep, to: outPath)
}

// MARK: - Run Generation

generateMacAppIcon(source: sourceImage, outPath: "\(outDir)/AppIcon-macos-1024.png")
generateVolumeIcon(source: sourceImage, outPath: "\(outDir)/VolumeIcon-1024.png")
generateBackgroundPNG(source: sourceImage, version: version, scale: 1, outPath: "\(outDir)/background@1x.png")
generateBackgroundPNG(source: sourceImage, version: version, scale: 2, outPath: "\(outDir)/background@2x.png")
