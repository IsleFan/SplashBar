// 產生 Resources/AppIcon.icns：swift scripts/make-icon.swift
import AppKit

func render(_ px: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024
    // macOS 圖示格線：824×824 圓角方塊置中
    let body = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let squircle = NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(starting: NSColor(red: 0.10, green: 0.16, blue: 0.36, alpha: 1),
               ending: NSColor(red: 0.04, green: 0.42, blue: 0.62, alpha: 1))!.draw(in: squircle, angle: 90)

    let c = NSPoint(x: 512 * s, y: 512 * s)
    let r: CGFloat = 290 * s, w: CGFloat = 64 * s
    let track = NSBezierPath(); track.appendArc(withCenter: c, radius: r, startAngle: 0, endAngle: 360)
    track.lineWidth = w; NSColor.white.withAlphaComponent(0.18).setStroke(); track.stroke()
    // 三段弧：綠→橘→紅，象徵用量門檻
    for (from, to, color) in [(0.0, 0.62, NSColor.systemGreen), (0.62, 0.78, NSColor.systemOrange), (0.78, 0.86, NSColor.systemRed)] {
        let a = NSBezierPath()
        a.appendArc(withCenter: c, radius: r, startAngle: 90 - 360 * from, endAngle: 90 - 360 * to, clockwise: true)
        a.lineWidth = w; a.lineCapStyle = .round; color.setStroke(); a.stroke()
    }
    let cfg = NSImage.SymbolConfiguration(pointSize: 300 * s, weight: .semibold)
        .applying(.init(paletteColors: [NSColor(red: 0.45, green: 0.92, blue: 1, alpha: 1)]))
    if let drop = NSImage(systemSymbolName: "drop.fill", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        let d = drop.size
        drop.draw(in: NSRect(x: c.x - d.width / 2, y: c.y - d.height / 2, width: d.width, height: d.height))
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let dir = URL(fileURLWithPath: "Resources/AppIcon.iconset")
try? FileManager.default.removeItem(at: dir)
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! render(base * scale).representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(name))
    }
}
