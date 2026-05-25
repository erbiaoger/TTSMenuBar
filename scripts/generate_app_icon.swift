#!/usr/bin/env swift
//
// Purpose:
// Generate the raster source image used to build the macOS app icon for
// TTSMenuBar. The drawing is vector-based in AppKit so the packaging script
// can regenerate the icon deterministically on every build.
//
// Usage:
//   ./scripts/generate_app_icon.swift --output /tmp/TTSMenuBar-icon.png
//   ./scripts/generate_app_icon.swift --output /tmp/TTSMenuBar-icon.png --size 1024
//   ./scripts/generate_app_icon.swift --help
//
// Output:
// - Writes a square PNG file to the requested `--output` path.
// - Default size is 1024x1024 pixels.
// - Exits with a non-zero status if required arguments are missing.

import AppKit
import Foundation

struct Arguments {
    var outputPath: String?
    var size: CGFloat = 1024
}

func usage() {
    let text = """
    Generate the TTSMenuBar icon source PNG.

    Options:
      --output <path>   Required PNG output path.
      --size <pixels>   Optional square pixel size. Default: 1024.
      --help            Show this help.
    """
    print(text)
}

func parseArguments() -> Arguments {
    var arguments = Arguments()
    var iterator = CommandLine.arguments.dropFirst().makeIterator()

    while let argument = iterator.next() {
        switch argument {
        case "--output":
            arguments.outputPath = iterator.next()
        case "--size":
            if let value = iterator.next(), let parsed = Double(value), parsed > 0 {
                arguments.size = CGFloat(parsed)
            }
        case "--help", "-h":
            usage()
            exit(0)
        default:
            fputs("Unknown argument: \(argument)\n", stderr)
            usage()
            exit(2)
        }
    }

    guard arguments.outputPath != nil else {
        fputs("Missing required --output path.\n", stderr)
        usage()
        exit(2)
    }

    return arguments
}

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1.0) -> NSColor {
    NSColor(calibratedRed: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

func drawRoundedRect(in rect: NSRect, radius: CGFloat) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    path.fill()
}

func fillLinearGradient(in rect: NSRect, colors: [NSColor], angle: CGFloat) {
    let gradient = NSGradient(colors: colors)!
    gradient.draw(in: NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.23, yRadius: rect.height * 0.23), angle: angle)
}

func createSpeechBubblePath(in rect: NSRect) -> NSBezierPath {
    let body = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.22, yRadius: rect.height * 0.22)
    let tail = NSBezierPath()
    tail.move(to: NSPoint(x: rect.minX + rect.width * 0.29, y: rect.minY))
    tail.line(to: NSPoint(x: rect.minX + rect.width * 0.20, y: rect.minY - rect.height * 0.16))
    tail.line(to: NSPoint(x: rect.minX + rect.width * 0.44, y: rect.minY))
    tail.close()
    body.append(tail)
    return body
}

func drawWave(center: NSPoint, radius: CGFloat, lineWidth: CGFloat, startAngle: CGFloat, endAngle: CGFloat, color: NSColor) {
    let path = NSBezierPath()
    path.lineWidth = lineWidth
    color.setStroke()
    path.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
    path.stroke()
}

func renderIcon(size: CGFloat) -> NSImage {
    let imageSize = NSSize(width: size, height: size)
    let image = NSImage(size: imageSize)
    image.lockFocus()

    let bounds = NSRect(origin: .zero, size: imageSize)

    fillLinearGradient(
        in: bounds,
        colors: [
            color(16, 46, 79),
            color(19, 97, 138),
            color(35, 176, 156)
        ],
        angle: -35
    )

    color(255, 255, 255, 0.10).setFill()
    drawRoundedRect(
        in: bounds.insetBy(dx: size * 0.065, dy: size * 0.065).offsetBy(dx: 0, dy: size * 0.015),
        radius: size * 0.16
    )

    let bubbleRect = NSRect(
        x: size * 0.18,
        y: size * 0.29,
        width: size * 0.53,
        height: size * 0.42
    )
    let bubblePath = createSpeechBubblePath(in: bubbleRect)
    color(248, 252, 255, 0.96).setFill()
    bubblePath.fill()

    let waveColor = color(24, 108, 133)
    let waveCenter = NSPoint(x: size * 0.47, y: size * 0.50)
    drawWave(center: waveCenter, radius: size * 0.075, lineWidth: size * 0.038, startAngle: -45, endAngle: 45, color: waveColor)
    drawWave(center: waveCenter, radius: size * 0.128, lineWidth: size * 0.032, startAngle: -42, endAngle: 42, color: waveColor)

    let menuBarRect = NSRect(
        x: size * 0.73,
        y: size * 0.26,
        width: size * 0.13,
        height: size * 0.48
    )
    let menuBarPath = NSBezierPath(roundedRect: menuBarRect, xRadius: size * 0.05, yRadius: size * 0.05)
    color(248, 252, 255, 0.94).setFill()
    menuBarPath.fill()

    let capsuleWidth = size * 0.068
    let capsuleX = menuBarRect.midX - capsuleWidth / 2
    for offset in [0.35, 0.5, 0.65] {
        let capsuleRect = NSRect(
            x: capsuleX,
            y: menuBarRect.minY + menuBarRect.height * offset,
            width: capsuleWidth,
            height: size * 0.032
        )
        let capsule = NSBezierPath(roundedRect: capsuleRect, xRadius: size * 0.016, yRadius: size * 0.016)
        waveColor.setFill()
        capsule.fill()
    }

    let accentDot = NSBezierPath(ovalIn: NSRect(x: size * 0.76, y: size * 0.67, width: size * 0.07, height: size * 0.07))
    color(255, 193, 87).setFill()
    accentDot.fill()

    image.unlockFocus()
    return image
}

let arguments = parseArguments()
let outputURL = URL(fileURLWithPath: arguments.outputPath!)
let image = renderIcon(size: arguments.size)

guard
    let tiffData = image.tiffRepresentation,
    let bitmap = NSBitmapImageRep(data: tiffData),
    let pngData = bitmap.representation(using: .png, properties: [:])
else {
    fputs("Failed to render PNG data.\n", stderr)
    exit(1)
}

try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outputURL)
print("Wrote icon PNG to \(outputURL.path)")
