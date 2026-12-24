import AppKit

let dest = URL(fileURLWithPath: CommandLine.arguments.last!)
for w in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let n = w * factor
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: 1024, height: 1024)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let bg = NSBezierPath(
            roundedRect: NSRect(x: 75, y: 75, width: 874, height: 874), xRadius: 204, yRadius: 204)
        NSGradient(
            starting: NSColor(srgbRed: 1, green: 0.64, blue: 0.22, alpha: 1),
            ending: NSColor(srgbRed: 1, green: 0.37, blue: 0.04, alpha: 1))!.draw(in: bg, angle: -90)
        let dark = NSColor(srgbRed: 0.105, green: 0.116, blue: 0.101, alpha: 1)
        dark.setFill()
        let body = NSBezierPath(
            roundedRect: NSRect(x: 162, y: 290, width: 700, height: 530), xRadius: 136, yRadius: 136)
        body.fill()
        let tip = NSBezierPath()
        tip.move(to: NSPoint(x: 512, y: 301))
        tip.line(to: NSPoint(x: 710, y: 177))
        tip.line(to: NSPoint(x: 679, y: 301))
        tip.fill()
        let attr = NSAttributedString(
            string: "81",
            attributes: [
                .foregroundColor: NSColor.white,
                .font: NSFont(name: "HelveticaNeue-BoldItalic", size: 457)
                    ?? NSFont.boldSystemFont(ofSize: 440), .kern: -18,
            ])
        attr.draw(at: NSPoint(x: (1024 - attr.size().width) / 2 - 14, y: 565 - attr.size().height / 2))
        NSGraphicsContext.restoreGraphicsState()
        let path = "icon_" + String(w) + "x" + String(w) + (factor == 2 ? "@2x" : "") + ".png"
        try! rep.representation(using: .png, properties: [:])!.write(to: dest.appendingPathComponent(path))
    }
}
