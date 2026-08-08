//
//  ClipboardExporter.swift
//  QuickCapture
//

import AppKit

enum ClipboardExporter {
    static func copy(_ image: CGImage) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        // Mantener píxeles nativos (Retina) sin reescalar al copiar.
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: image.width, height: image.height)

        guard let png = rep.representation(using: .png, properties: [:]) else {
            let fallback = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
            pasteboard.clearContents()
            pasteboard.writeObjects([fallback])
            return
        }

        pasteboard.declareTypes([.png], owner: nil)
        pasteboard.setData(png, forType: .png)
    }
}
