//
//  FileExporter.swift
//  QuickCapture
//

import AppKit
import ImageIO
import UniformTypeIdentifiers

enum FileExporter {
    @MainActor
    @discardableResult
    static func savePNG(_ image: CGImage) -> Bool {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = defaultFileName()
        panel.title = "Guardar captura"

        guard panel.runModal() == .OK, let url = panel.url else {
            return false
        }

        return writePNG(image, to: url)
    }

    static func writePNG(_ image: CGImage, to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }

    private static func defaultFileName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "QuickCapture-\(formatter.string(from: Date())).png"
    }
}
