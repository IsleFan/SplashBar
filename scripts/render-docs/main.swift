// 離屏繪製 README 用的截圖：scripts/render-docs.sh
import AppKit
import SwiftUI

@MainActor
func render<V: View>(_ view: V, to path: String, dark: Bool) {
    let host = NSHostingView(rootView: view.environment(\.colorScheme, dark ? .dark : .light))
    host.frame = NSRect(origin: .zero, size: host.fittingSize)
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.backgroundColor = .windowBackgroundColor
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    host.display()
    let scale: CGFloat = 2
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * scale),
                               pixelsHigh: Int(host.bounds.height * scale), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = host.bounds.size
    NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
        host.cacheDisplay(in: host.bounds, to: rep)
    }
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    print("wrote", path)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let out = CommandLine.arguments[1]
Task { @MainActor in
    let m = Monitor()
    await m.refresh()
    try? await Task.sleep(for: .seconds(1))
    render(PanelView().environmentObject(m).background(Color(nsColor: .windowBackgroundColor)),
           to: out + "/panel.png", dark: true)
    render(SettingsView().environmentObject(m).background(Color(nsColor: .windowBackgroundColor)), to: out + "/settings.png", dark: true)
    exit(0)
}
app.run()
