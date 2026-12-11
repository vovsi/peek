// Renders the app icon: a window slid aside from its outline, with an arrow pointing back.
// Usage: swift scripts/make-icon.swift <output-dir>   (writes AppIcon.iconset PNGs)
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
}

/// Draws a window at `rect` (canvas coordinates, y up) with a title bar and traffic lights.
func drawWindow(_ ctx: CGContext, _ rect: CGRect, solid: Bool) {
    let radius: CGFloat = 46
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    let barHeight: CGFloat = 96

    if solid {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -26), blur: 60, color: color(0x0B1033, 0.55))
        ctx.addPath(path)
        ctx.setFillColor(color(0xFFFFFF))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.drawLinearGradient(gradient([color(0xFFFFFF), color(0xE9EEFB)]),
                               start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY), options: [])
        let bar = CGRect(x: rect.minX, y: rect.maxY - barHeight, width: rect.width, height: barHeight)
        ctx.setFillColor(color(0xDDE4F7))
        ctx.fill(bar)
        ctx.setFillColor(color(0xC9D3EE))
        ctx.fill(CGRect(x: rect.minX, y: bar.minY - 3, width: rect.width, height: 3))

        // Content lines.
        let lineColor = color(0xC5CEE8)
        let left = rect.minX + 56
        var y = bar.minY - 78
        for width in [0.62, 0.48, 0.70, 0.40] {
            let line = CGRect(x: left, y: y, width: (rect.width - 112) * width, height: 26)
            ctx.addPath(CGPath(roundedRect: line, cornerWidth: 13, cornerHeight: 13, transform: nil))
            ctx.setFillColor(lineColor)
            ctx.fillPath()
            y -= 60
        }
        ctx.restoreGState()

        let dots: [UInt32] = [0xFF5F57, 0xFEBC2E, 0x28C840]
        for (i, hex) in dots.enumerated() {
            let c = CGPoint(x: rect.minX + 56 + CGFloat(i) * 46, y: rect.maxY - barHeight / 2)
            ctx.setFillColor(color(hex))
            ctx.fillEllipse(in: CGRect(x: c.x - 15, y: c.y - 15, width: 30, height: 30))
        }
    } else {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(color(0xFFFFFF, 0.10))
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(color(0xFFFFFF, 0.75))
        ctx.setLineWidth(10)
        ctx.setLineDash(phase: 0, lengths: [34, 24])
        ctx.strokePath()
        ctx.restoreGState()
    }
}

func render(size: Int) -> Data {
    let canvas: CGFloat = 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    ctx.scaleBy(x: CGFloat(size) / canvas, y: CGFloat(size) / canvas)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Background squircle (macOS grid: 824pt body inside a 1024pt canvas).
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.30))
    ctx.addPath(bodyPath)
    ctx.setFillColor(color(0x3B4BD8))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    ctx.drawLinearGradient(gradient([color(0x6D5CF6), color(0x3B6CF0), color(0x1FB5E8)]),
                           start: CGPoint(x: body.minX, y: body.maxY), end: CGPoint(x: body.maxX, y: body.minY),
                           options: [])
    // Soft top highlight.
    ctx.drawRadialGradient(gradient([color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)]),
                           startCenter: CGPoint(x: 360, y: 880), startRadius: 0,
                           endCenter: CGPoint(x: 360, y: 880), endRadius: 520, options: [])

    // Where the window was, and where it has been peeked to.
    let origin = CGRect(x: 214, y: 280, width: 500, height: 420)
    drawWindow(ctx, origin, solid: false)

    // Return arrow from the moved window back to its place.
    ctx.saveGState()
    let start = CGPoint(x: 600, y: 236)
    let control = CGPoint(x: 450, y: 130)
    let end = CGPoint(x: 318, y: 214)
    let arrow = CGMutablePath()
    arrow.move(to: start)
    arrow.addQuadCurve(to: end, control: control)
    ctx.addPath(arrow)
    ctx.setStrokeColor(color(0xFFFFFF))
    ctx.setLineWidth(24)
    ctx.setLineCap(.round)
    ctx.strokePath()

    // Head aligned with the curve's tangent at its end.
    let len = hypot(end.x - control.x, end.y - control.y)
    let dir = CGPoint(x: (end.x - control.x) / len, y: (end.y - control.y) / len)
    let perp = CGPoint(x: -dir.y, y: dir.x)
    let tip = CGPoint(x: end.x + dir.x * 34, y: end.y + dir.y * 34)
    let back = CGPoint(x: end.x - dir.x * 30, y: end.y - dir.y * 30)
    let head = CGMutablePath()
    head.move(to: tip)
    head.addLine(to: CGPoint(x: back.x + perp.x * 44, y: back.y + perp.y * 44))
    head.addLine(to: CGPoint(x: back.x - perp.x * 44, y: back.y - perp.y * 44))
    head.closeSubpath()
    ctx.addPath(head)
    ctx.setFillColor(color(0xFFFFFF))
    ctx.setStrokeColor(color(0xFFFFFF))
    ctx.setLineJoin(.round)
    ctx.setLineWidth(12)
    ctx.drawPath(using: .fillStroke)
    ctx.restoreGState()

    drawWindow(ctx, origin.offsetBy(dx: 120, dy: 96), solid: true)
    ctx.restoreGState()

    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(name: String, px: Int)] = [
    ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
    ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512),
    ("512x512", 512), ("512x512@2x", 1024),
]
for entry in sizes {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent("icon_\(entry.name).png")
    try render(size: entry.px).write(to: url)
}
print("Wrote \(sizes.count) images to \(outDir)")
