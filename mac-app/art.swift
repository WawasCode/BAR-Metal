// Draws the app icon and the picture behind the icon in the disk image: art <output folder>
import AppKit

let folder = URL(filePath: CommandLine.arguments[1])

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func write(_ name: String, points: NSSize, scale: CGFloat, draw: () -> Void) {
    let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(points.width * scale), pixelsHigh: Int(points.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    image.size = points
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    draw()
    try! image.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
}

func text(_ string: String, _ font: NSFont, _ color: NSColor, in box: NSRect, align: NSTextAlignment = .left) {
    let style = NSMutableParagraphStyle()
    style.alignment = align
    style.lineSpacing = 2
    string.draw(in: box, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
}

func drawIcon() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: color(0x2F7FA8), ending: color(0x0A1B2E))!.draw(in: tile, angle: -90)
    let hexagon = NSBezierPath()
    for corner in 0..<6 {
        let angle = CGFloat(corner) * .pi / 3 + .pi / 6
        let point = NSPoint(x: 512 + 330 * cos(angle), y: 512 + 330 * sin(angle))
        corner == 0 ? hexagon.move(to: point) : hexagon.line(to: point)
    }
    hexagon.close()
    hexagon.lineWidth = 26
    hexagon.lineJoinStyle = .round
    color(0x7FD1F0).withAlphaComponent(0.55).setStroke()
    hexagon.stroke()
    let font = NSFont(name: "HelveticaNeue-CondensedBlack", size: 270) ?? .boldSystemFont(ofSize: 240)
    text("BAR", font, .white, in: NSRect(x: 100, y: 352, width: 824, height: 320), align: .center)
}

func drawBackground() {
    // The left half sits behind the app's name, which Finder writes in black or white, so it has to work with both.
    NSGradient(starting: color(0x8FA3B5), ending: color(0x76899B))!.draw(in: NSRect(x: 0, y: 0, width: 250, height: 340), angle: -90)
    NSGradient(starting: color(0x16334D), ending: color(0x0A1B2E))!.draw(in: NSRect(x: 250, y: 0, width: 390, height: 340), angle: -90)
    text("Double-click the icon to install and play", .boldSystemFont(ofSize: 16), .white,
         in: NSRect(x: 278, y: 262, width: 350, height: 26))
    text("It downloads 2.1 GB. Next time, open it from Applications.", .systemFont(ofSize: 13), color(0xB9CBDA),
         in: NSRect(x: 278, y: 238, width: 350, height: 20))
    text("macOS will say that it could not verify the app, because it is not from the App Store. To open it anyway:",
         .systemFont(ofSize: 13), .white, in: NSRect(x: 278, y: 168, width: 336, height: 40))
    text("1.  Click Done\n2.  Open System Settings, then Privacy & Security\n3.  Scroll down and click Open Anyway",
         .systemFont(ofSize: 13), .white, in: NSRect(x: 278, y: 92, width: 350, height: 66))
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = CGFloat(size * scale)
        write("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png", points: NSSize(width: 1024, height: 1024),
              scale: pixels / 1024, draw: drawIcon)
    }
}
write("background.png", points: NSSize(width: 640, height: 340), scale: 1, draw: drawBackground)
write("background@2x.png", points: NSSize(width: 640, height: 340), scale: 2, draw: drawBackground)
