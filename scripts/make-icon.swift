import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for (points, scale) in [16, 32, 128, 256, 512].flatMap({ size in [1, 2].map { (size, $0) } }) {
    let pixels = points * scale
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels) / 1024
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x * s, y: y * s, width: w * s, height: h * s), xRadius: r * s, yRadius: r * s)
    }
    NSGradient(starting: NSColor(red: 0.10, green: 0.45, blue: 0.47, alpha: 1),
               ending: NSColor(red: 0.04, green: 0.22, blue: 0.30, alpha: 1))!
        .draw(in: box(100, 100, 824, 824, 185), angle: -90)
    NSColor(red: 0.98, green: 0.78, blue: 0.42, alpha: 1).setFill()
    box(230, 330, 230, 400, 44).fill()
    NSColor(white: 0.96, alpha: 1).setFill()
    box(500, 330, 294, 300, 40).fill()
    NSColor(red: 0.62, green: 0.85, blue: 0.80, alpha: 1).setFill()
    box(190, 262, 644, 46, 23).fill()
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try rep.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
}
