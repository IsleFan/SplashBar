import AppKit
import SwiftUI

extension MemorySnapshot.Pressure {
    var nsColor: NSColor {
        switch self {
        case .normal: return .systemGreen
        case .warning: return .systemOrange
        case .critical: return .systemRed
        case .unknown: return .systemGray
        }
    }
    var color: Color { Color(nsColor: nsColor) }
}

/// 用量環顏色依使用率：< 75% 綠、75–90% 橘、≥ 90% 紅。
func usageNSColor(_ fraction: Double) -> NSColor {
    fraction >= 0.90 ? .systemRed : fraction >= 0.75 ? .systemOrange : .systemGreen
}

/// 顯示方式：狀態列文字顯示已用 GB 或百分比。
enum MemoryDisplay: String, CaseIterable, Identifiable {
    case percent, gigabytes
    var id: String { rawValue }
    var title: String { self == .percent ? "百分比" : "GB" }

    func text(_ m: MemorySnapshot) -> String {
        switch self {
        case .percent: return "\(Int((m.usedFraction * 100).rounded()))%"
        case .gigabytes: return String(format: "%.0fG", Double(m.used) / 1_073_741_824)
        }
    }
}

/// 狀態列圖示：外圈是統一記憶體用量環（顏色依使用率，見 usageNSColor），中間水滴表示 Splash 狀態
/// （青色實心＝API 就緒、黃色空心＝載入中、灰色空心＝已停止）。非 template 圖，才能保留顏色。
enum StatusIcon {
    static func image(fraction: Double, running: Bool, ready: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = 7.6
            let lineWidth: CGFloat = 2.2

            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            track.lineWidth = lineWidth
            NSColor.secondaryLabelColor.withAlphaComponent(0.45).setStroke()
            track.stroke()

            let f = max(0.02, min(1, fraction))
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius,
                          startAngle: 90, endAngle: 90 - 360 * f, clockwise: true)
            arc.lineWidth = lineWidth
            arc.lineCapStyle = .round
            usageNSColor(fraction).setStroke()
            arc.stroke()

            let name = running ? (ready ? "drop.fill" : "drop") : "drop"
            let tint: NSColor = running ? (ready ? .systemTeal : .systemYellow) : .systemGray
            let config = NSImage.SymbolConfiguration(pointSize: 8, weight: .bold)
                .applying(.init(paletteColors: [tint]))
            if let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) {
                let s = sym.size
                sym.draw(in: NSRect(x: center.x - s.width / 2, y: center.y - s.height / 2,
                                    width: s.width, height: s.height))
            }
            return true
        }
        img.isTemplate = false
        return img
    }
}
