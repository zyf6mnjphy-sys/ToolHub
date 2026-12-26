import AppKit

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: generate_icon.swift <iconset_dir>\n", stderr)
    exit(1)
}

let iconset = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func renderIcon(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(pixels), y: CGFloat(pixels))

    let tile = CGRect(x: 0.08, y: 0.08, width: 0.84, height: 0.84)
    let path = CGPath(roundedRect: tile, cornerWidth: 0.19, cornerHeight: 0.19, transform: nil)
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let colors = [
        CGColor(red: 0.13, green: 0.63, blue: 0.96, alpha: 1),
        CGColor(red: 0.24, green: 0.24, blue: 0.79, alpha: 1)
    ] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0.15, y: 0.9), end: CGPoint(x: 0.85, y: 0.1), options: [])
    ctx.restoreGState()

    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.28))
    ctx.setLineWidth(0.012)
    ctx.strokePath()

    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.97))
    ctx.setLineWidth(0.041)
    for x in [0.277, 0.542] {
        for y in [0.277, 0.542] {
            let cell = CGRect(x: x, y: y, width: 0.18, height: 0.18)
            ctx.addPath(CGPath(roundedRect: cell, cornerWidth: 0.032, cornerHeight: 0.032, transform: nil))
        }
    }
    ctx.strokePath()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let name = "icon_\(size)x\(size)\(suffix).png"
        try renderIcon(pixels: size * scale).write(to: iconset.appendingPathComponent(name))
    }
}
