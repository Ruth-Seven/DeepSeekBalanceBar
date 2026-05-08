import AppKit
import Foundation

let outputURL = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".build/DeepSeekBalanceBar.icns")
let iconsetURL = outputURL.deletingPathExtension().appendingPathExtension("iconset")
let fileManager = FileManager.default

try? fileManager.removeItem(at: iconsetURL)
try fileManager.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

let specs: [(name: String, pixels: CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func drawIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()

    NSColor.clear.setFill()
    NSRect(x: 0, y: 0, width: size, height: size).fill()

    let scale = size / 1024
    let strokeWidth = max(2, 64 * scale)
    let markWidth = max(1.5, 40 * scale)

    NSColor.black.setStroke()
    NSColor.white.setFill()

    let cup = NSBezierPath()
    cup.lineWidth = strokeWidth
    cup.lineCapStyle = .round
    cup.lineJoinStyle = .round
    cup.move(to: NSPoint(x: 288 * scale, y: 800 * scale))
    cup.line(to: NSPoint(x: 720 * scale, y: 800 * scale))
    cup.line(to: NSPoint(x: 662 * scale, y: 260 * scale))
    cup.curve(
        to: NSPoint(x: 354 * scale, y: 260 * scale),
        controlPoint1: NSPoint(x: 630 * scale, y: 180 * scale),
        controlPoint2: NSPoint(x: 386 * scale, y: 180 * scale)
    )
    cup.close()
    cup.fill()
    cup.stroke()

    let handle = NSBezierPath()
    handle.lineWidth = strokeWidth
    handle.lineCapStyle = .round
    handle.lineJoinStyle = .round
    handle.move(to: NSPoint(x: 718 * scale, y: 670 * scale))
    handle.curve(
        to: NSPoint(x: 718 * scale, y: 430 * scale),
        controlPoint1: NSPoint(x: 880 * scale, y: 662 * scale),
        controlPoint2: NSPoint(x: 880 * scale, y: 438 * scale)
    )
    handle.stroke()

    let marks: [(CGFloat, CGFloat)] = [
        (670, 160),
        (560, 230),
        (450, 160)
    ]

    for (y, length) in marks {
        let mark = NSBezierPath()
        mark.lineWidth = markWidth
        mark.lineCapStyle = .round
        mark.move(to: NSPoint(x: 365 * scale, y: y * scale))
        mark.line(to: NSPoint(x: (365 + length) * scale, y: y * scale))
        mark.stroke()
    }

    image.unlockFocus()
    return image
}

for spec in specs {
    let image = drawIcon(size: spec.pixels)
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "DeepSeekBalanceBarIcon", code: 1)
    }
    try png.write(to: iconsetURL.appendingPathComponent(spec.name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]
try process.run()
process.waitUntilExit()

guard process.terminationStatus == 0 else {
    throw NSError(domain: "DeepSeekBalanceBarIcon", code: Int(process.terminationStatus))
}
