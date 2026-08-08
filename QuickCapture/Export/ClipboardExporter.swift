//
//  ClipboardExporter.swift
//  QuickCapture
//

import AppKit

enum ClipboardExporter {
    static func copy(_ image: CGImage) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        let rep = NSBitmapImageRep(cgImage: image)
        let nsImage = NSImage(size: NSSize(width: image.width, height: image.height))
        nsImage.addRepresentation(rep)

        // PNG + NSImage para máxima compatibilidad al pegar.
        if let png = rep.representation(using: .png, properties: [:]) {
            pasteboard.declareTypes([.png, .tiff], owner: nil)
            pasteboard.setData(png, forType: .png)
            if let tiff = nsImage.tiffRepresentation {
                pasteboard.setData(tiff, forType: .tiff)
            }
        } else {
            pasteboard.clearContents()
            pasteboard.writeObjects([nsImage])
        }
    }
}
