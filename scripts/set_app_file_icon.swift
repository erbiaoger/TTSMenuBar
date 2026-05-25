#!/usr/bin/env swift
//
// Purpose:
// Assign a custom Finder file icon to a macOS .app bundle or any filesystem
// item, using a PNG/JPEG image. This complements CFBundleIconFile so Finder
// can display the icon even when LaunchServices caches are stale.
//
// Usage:
//   ./scripts/set_app_file_icon.swift --image /tmp/icon.png --target /Applications/MyApp.app
//   ./scripts/set_app_file_icon.swift --help
//
// Output:
// - Prints the target path when the icon is applied successfully.
// - Exits with a non-zero status when arguments are missing or loading fails.

import AppKit
import Foundation

struct Arguments {
    var imagePath: String?
    var targetPath: String?
}

func usage() {
    print("""
    Assign a custom Finder icon to a file or app bundle.

    Options:
      --image <path>    Required source image path.
      --target <path>   Required target file or bundle path.
      --help            Show this help.
    """)
}

func parseArguments() -> Arguments {
    var arguments = Arguments()
    var iterator = CommandLine.arguments.dropFirst().makeIterator()

    while let argument = iterator.next() {
        switch argument {
        case "--image":
            arguments.imagePath = iterator.next()
        case "--target":
            arguments.targetPath = iterator.next()
        case "--help", "-h":
            usage()
            exit(0)
        default:
            fputs("Unknown argument: \(argument)\n", stderr)
            usage()
            exit(2)
        }
    }

    guard arguments.imagePath != nil, arguments.targetPath != nil else {
        fputs("Both --image and --target are required.\n", stderr)
        usage()
        exit(2)
    }

    return arguments
}

let arguments = parseArguments()
let imageURL = URL(fileURLWithPath: arguments.imagePath!)
let targetPath = arguments.targetPath!

guard let image = NSImage(contentsOf: imageURL) else {
    fputs("Failed to load source image: \(imageURL.path)\n", stderr)
    exit(1)
}

let success = NSWorkspace.shared.setIcon(image, forFile: targetPath, options: [])
guard success else {
    fputs("Failed to set custom icon for: \(targetPath)\n", stderr)
    exit(1)
}

print("Applied custom file icon to \(targetPath)")
