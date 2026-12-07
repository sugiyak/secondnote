// Draws the app icon. Run with: swift scripts/make-icon.swift
import AppKit

let folder = FileManager.default.temporaryDirectory.appending(path: "AppIcon.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels) / 1024
    let green = NSColor(red: 0.14, green: 0.52, blue: 0.26, alpha: 1)
    let cream = NSColor(red: 1, green: 0.95, blue: 0.84, alpha: 1)

    let tile = NSBezierPath(roundedRect: NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s), xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(starting: green.blended(withFraction: 0.18, of: .white)!, ending: green)!.draw(in: tile, angle: -90)

    // Sound that turns into lines of text
    cream.setFill()
    for (i, height) in [150, 300, 420, 240].enumerated() {
        let h = CGFloat(height) * s
        NSBezierPath(roundedRect: NSRect(x: CGFloat(232 + i * 78) * s, y: 512 * s - h / 2, width: 42 * s, height: h), xRadius: 21 * s, yRadius: 21 * s).fill()
    }
    for (i, width) in [230, 170, 230].enumerated() {
        NSBezierPath(roundedRect: NSRect(x: 562 * s, y: CGFloat(601 - i * 110) * s, width: CGFloat(width) * s, height: 42 * s), xRadius: 21 * s, yRadius: 21 * s).fill()
    }
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: folder.appending(path: "icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: folder.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["--convert", "icns", "--output", "Resources/AppIcon.icns", folder.path]
try iconutil.run()
iconutil.waitUntilExit()
