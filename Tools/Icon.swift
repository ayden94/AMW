import AppKit

// Draw at native resolution for every icon size, including the menu-bar-scale artwork.
func render(_ size: Int, to url: URL) throws {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size,
        pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32),
        let context = NSGraphicsContext(bitmapImageRep: bitmap) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    let scale = CGFloat(size) / 1024
    context.cgContext.scaleBy(x: scale, y: scale)
    func color(_ hex: Int, _ opacity: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: opacity)
    }
    func disc(_ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: NSRect(x: 512-radius, y: 512-radius, width: 2*radius, height: 2*radius))
    }
    func stroke(_ path: NSBezierPath, _ ink: NSColor, _ width: CGFloat) {
        ink.setStroke()
        path.lineWidth = width
        path.stroke()
    }
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 190, yRadius: 190)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: -15)
    shadow.shadowBlurRadius = 25 * scale
    shadow.shadowColor = .black.withAlphaComponent(0.36)
    shadow.set()
    NSColor.black.setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [color(0x532035), color(0x200e22), color(0x0d0b19)])?.draw(in: tile, angle: -70)
    stroke(tile, color(0xffffff, 0.22), 5)
    NSGradient(colors: [color(0xff9868), color(0xff4859), color(0xd90958), color(0x780633)])?
        .draw(in: disc(338), angle: -55)
    stroke(disc(336), color(0xffb9a6, 0.6), 4)
    if size >= 64 {
        for radius in stride(from: 185, through: 326, by: 8) {
            stroke(disc(CGFloat(radius)), color(0x450020, 0.25), 3)
        }
    }
    disc(333).addClip()
    for angle in [125.0, 305] {
        for index in -50...50 {
            let ray = NSBezierPath()
            ray.move(to: NSPoint(x: 512, y: 512))
            let start = angle + Double(index) * 0.65
            ray.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: 338,
                          startAngle: start, endAngle: start + 0.7)
            ray.close()
            color(0xffebcb, 0.27 * pow(1 - abs(Double(index)) / 50, 1.4)).setFill()
            ray.fill()
        }
    }
    NSGradient(colors: [color(0x580f2e), color(0x1b091e)])?.draw(in: disc(171), angle: -70)
    stroke(disc(171), color(0xffdda9, 0.66), 4)
    let play = NSBezierPath()
    play.move(to: NSPoint(x: 464, y: 592))
    play.line(to: NSPoint(x: 595, y: 512))
    play.line(to: NSPoint(x: 464, y: 432))
    play.close()
    play.lineJoinStyle = .round
    color(0xfff6e8).setFill()
    play.fill()
    stroke(play, color(0xfff6e8), 30)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: url)
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let name = "icon_\(points)x\(points)" + (factor == 2 ? "@2x" : "") + ".png"
        try render(points * factor, to: directory.appendingPathComponent(name))
    }
}
