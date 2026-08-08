//
//  EditorViewModel.swift
//  QuickCapture
//

import AppKit
import CoreGraphics
import Foundation
import SwiftUI

enum EditorTool: String, CaseIterable, Identifiable {
    case crop
    case spotlightRect
    case spotlightCircle
    case marker

    var id: String { rawValue }

    var title: String {
        switch self {
        case .crop: return "Recortar"
        case .spotlightRect: return "Fondo □"
        case .spotlightCircle: return "Fondo ○"
        case .marker: return "Resaltador"
        }
    }

    var systemImage: String {
        switch self {
        case .crop: return "crop"
        case .spotlightRect: return "rectangle.dashed"
        case .spotlightCircle: return "circle.dashed"
        case .marker: return "pencil.tip"
        }
    }
}

enum MarkerShape: String, CaseIterable, Identifiable {
    case rect
    case circle
    case freehand

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rect: return "Cuadrado"
        case .circle: return "Círculo"
        case .freehand: return "Dibujar"
        }
    }

    var systemImage: String {
        switch self {
        case .rect: return "square"
        case .circle: return "circle"
        case .freehand: return "scribble"
        }
    }
}

enum CropHandle: CaseIterable {
    case topLeft, top, topRight
    case left, right
    case bottomLeft, bottom, bottomRight
    case move
}

struct SpotlightAnnotation: Identifiable, Equatable {
    enum Shape: Equatable {
        case rect
        case ellipse
    }

    let id = UUID()
    var shape: Shape
    var rect: CGRect
}

struct MarkerAnnotation: Identifiable, Equatable {
    enum Kind: Equatable {
        case rect(CGRect)
        case ellipse(CGRect)
        case freehand([CGPoint])
    }

    let id = UUID()
    var kind: Kind
    var color: RGBAColor
    var lineWidth: CGFloat
}

struct RGBAColor: Equatable {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
    var alpha: CGFloat

    static let yellow = RGBAColor(red: 1, green: 0.84, blue: 0, alpha: 1)
    static let red = RGBAColor(red: 1, green: 0.23, blue: 0.19, alpha: 1)
    static let blue = RGBAColor(red: 0.2, green: 0.48, blue: 1, alpha: 1)
    static let green = RGBAColor(red: 0.2, green: 0.78, blue: 0.35, alpha: 1)
    static let white = RGBAColor(red: 1, green: 1, blue: 1, alpha: 1)
    static let black = RGBAColor(red: 0, green: 0, blue: 0, alpha: 1)

    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(_ color: Color) {
        let ns = NSColor(color)
        let converted = ns.usingColorSpace(.sRGB) ?? ns
        red = converted.redComponent
        green = converted.greenComponent
        blue = converted.blueComponent
        alpha = converted.alphaComponent
    }
}

private struct EditorSnapshot {
    let image: CGImage
    let spotlights: [SpotlightAnnotation]
    let markers: [MarkerAnnotation]
    let selection: CGRect?
}

@MainActor
@Observable
final class EditorViewModel {
    private(set) var image: CGImage
    var tool: EditorTool = .crop
    var selection: CGRect?
    var spotlights: [SpotlightAnnotation] = []
    var markers: [MarkerAnnotation] = []
    var veilOpacity: CGFloat = 0.6
    var statusMessage: String?

    // Marker / resaltador settings
    var markerShape: MarkerShape = .rect
    var markerColor: RGBAColor = .yellow
    var markerLineWidth: CGFloat = 4
    var draftFreehand: [CGPoint] = []

    private var undoStack: [EditorSnapshot] = []
    private let maxUndoLevels = 40

    init(image: CGImage) {
        self.image = image
    }

    var canUndo: Bool {
        !undoStack.isEmpty || selection != nil || !draftFreehand.isEmpty
    }

    var imageSize: CGSize {
        CGSize(width: image.width, height: image.height)
    }

    var imageBounds: CGRect {
        CGRect(origin: .zero, size: imageSize)
    }

    // MARK: - Crop / selection geometry

    func beginSelection(at point: CGPoint) {
        selection = CGRect(origin: point, size: .zero)
    }

    func updateSelection(to point: CGPoint, from start: CGPoint) {
        selection = rect(from: start, to: point).intersection(imageBounds)
    }

    func setSelection(_ rect: CGRect) {
        selection = rect.standardized.intersection(imageBounds)
    }

    func moveSelection(by delta: CGSize) {
        guard var selection else { return }
        selection = selection.offsetBy(dx: delta.width, dy: delta.height)
        // Keep fully inside image
        if selection.minX < 0 { selection.origin.x = 0 }
        if selection.minY < 0 { selection.origin.y = 0 }
        if selection.maxX > imageSize.width { selection.origin.x = imageSize.width - selection.width }
        if selection.maxY > imageSize.height { selection.origin.y = imageSize.height - selection.height }
        self.selection = selection
    }

    func resizeSelection(handle: CropHandle, to point: CGPoint, anchor: CGRect) {
        var minX = anchor.minX
        var minY = anchor.minY
        var maxX = anchor.maxX
        var maxY = anchor.maxY
        let p = clamp(point, in: imageBounds)

        switch handle {
        case .topLeft:
            minX = min(p.x, maxX - 2)
            minY = min(p.y, maxY - 2)
        case .top:
            minY = min(p.y, maxY - 2)
        case .topRight:
            maxX = max(p.x, minX + 2)
            minY = min(p.y, maxY - 2)
        case .left:
            minX = min(p.x, maxX - 2)
        case .right:
            maxX = max(p.x, minX + 2)
        case .bottomLeft:
            minX = min(p.x, maxX - 2)
            maxY = max(p.y, minY + 2)
        case .bottom:
            maxY = max(p.y, minY + 2)
        case .bottomRight:
            maxX = max(p.x, minX + 2)
            maxY = max(p.y, minY + 2)
        case .move:
            return
        }

        selection = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            .intersection(imageBounds)
    }

    func clearSelection() {
        selection = nil
    }

    func applyCrop() {
        guard let selection, selection.width >= 2, selection.height >= 2 else {
            statusMessage = "Selecciona un área para recortar"
            return
        }

        let pixelRect = selection.integral.intersection(imageBounds)
        guard pixelRect.width >= 1, pixelRect.height >= 1,
              let cropped = image.cropping(to: pixelRect) else {
            statusMessage = "No se pudo recortar"
            return
        }

        pushUndo()

        let newBounds = CGRect(origin: .zero, size: CGSize(width: cropped.width, height: cropped.height))

        spotlights = spotlights.compactMap { spot in
            var r = spot.rect.offsetBy(dx: -pixelRect.origin.x, dy: -pixelRect.origin.y)
            r = r.intersection(newBounds)
            guard r.width > 1, r.height > 1 else { return nil }
            var updated = spot
            updated.rect = r
            return updated
        }

        markers = markers.compactMap { marker in
            switch marker.kind {
            case .rect(let r):
                var nr = r.offsetBy(dx: -pixelRect.origin.x, dy: -pixelRect.origin.y).intersection(newBounds)
                guard nr.width > 1, nr.height > 1 else { return nil }
                var updated = marker
                updated.kind = .rect(nr)
                return updated
            case .ellipse(let r):
                var nr = r.offsetBy(dx: -pixelRect.origin.x, dy: -pixelRect.origin.y).intersection(newBounds)
                guard nr.width > 1, nr.height > 1 else { return nil }
                var updated = marker
                updated.kind = .ellipse(nr)
                return updated
            case .freehand(let points):
                let shifted = points.map { CGPoint(x: $0.x - pixelRect.origin.x, y: $0.y - pixelRect.origin.y) }
                    .filter { newBounds.insetBy(dx: -2, dy: -2).contains($0) }
                guard shifted.count >= 2 else { return nil }
                var updated = marker
                updated.kind = .freehand(shifted)
                return updated
            }
        }

        image = cropped
        self.selection = nil
        statusMessage = "Recorte aplicado"
    }

    // MARK: - Spotlight (fondo oscuro)

    func commitSpotlight() {
        guard let selection, selection.width >= 2, selection.height >= 2 else {
            statusMessage = "Arrastra un área para el fondo"
            return
        }

        pushUndo()
        let shape: SpotlightAnnotation.Shape = tool == .spotlightCircle ? .ellipse : .rect
        spotlights.append(SpotlightAnnotation(shape: shape, rect: selection.integral))
        self.selection = nil
        statusMessage = "Fondo oscuro aplicado"
    }

    // MARK: - Marker / resaltador

    func beginFreehand(at point: CGPoint) {
        draftFreehand = [clamp(point, in: imageBounds)]
    }

    func appendFreehand(_ point: CGPoint) {
        let p = clamp(point, in: imageBounds)
        if let last = draftFreehand.last, hypot(last.x - p.x, last.y - p.y) < 1 { return }
        draftFreehand.append(p)
    }

    func commitMarker() {
        switch markerShape {
        case .rect, .circle:
            guard let selection, selection.width >= 2, selection.height >= 2 else {
                statusMessage = "Arrastra para dibujar la figura"
                return
            }
            pushUndo()
            let kind: MarkerAnnotation.Kind = markerShape == .circle
                ? .ellipse(selection.integral)
                : .rect(selection.integral)
            markers.append(MarkerAnnotation(kind: kind, color: markerColor, lineWidth: markerLineWidth))
            self.selection = nil
            statusMessage = "Figura añadida"
        case .freehand:
            guard draftFreehand.count >= 2 else {
                draftFreehand = []
                statusMessage = "Dibuja un trazo más largo"
                return
            }
            pushUndo()
            markers.append(MarkerAnnotation(kind: .freehand(draftFreehand), color: markerColor, lineWidth: markerLineWidth))
            draftFreehand = []
            statusMessage = "Trazo añadido"
        }
    }

    func undo() {
        // Cancel in-progress UI first, then restore committed edits.
        if !draftFreehand.isEmpty {
            draftFreehand = []
            statusMessage = "Trazo cancelado"
            return
        }
        if selection != nil {
            selection = nil
            statusMessage = "Selección cancelada"
            return
        }

        guard let snapshot = undoStack.popLast() else {
            statusMessage = "Nada que deshacer"
            return
        }

        image = snapshot.image
        spotlights = snapshot.spotlights
        markers = snapshot.markers
        selection = snapshot.selection
        draftFreehand = []
        statusMessage = "Deshecho (⌘Z)"
    }

    /// Backward-compatible alias used by the toolbar button.
    func undoLastAnnotation() {
        undo()
    }

    private func pushUndo() {
        undoStack.append(
            EditorSnapshot(
                image: image,
                spotlights: spotlights,
                markers: markers,
                selection: selection
            )
        )
        if undoStack.count > maxUndoLevels {
            undoStack.removeFirst()
        }
    }

    // MARK: - Export

    func renderedImage() -> CGImage {
        // Sin anotaciones: devolver la captura original (ya va en orientación correcta).
        if spotlights.isEmpty && markers.isEmpty {
            return image
        }

        let width = image.width
        let height = image.height
        let canvasHeight = CGFloat(height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return image
        }

        // No invertir el CTM: eso dejaba la imagen boca abajo al pegar/guardar.
        // Las anotaciones están en coords top-left; se convierten a bottom-left de CG.
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        if !spotlights.isEmpty {
            context.setFillColor(CGColor(gray: 0, alpha: veilOpacity))
            context.addRect(CGRect(x: 0, y: 0, width: width, height: height))
            for spot in spotlights {
                let r = cgRect(spot.rect, canvasHeight: canvasHeight)
                switch spot.shape {
                case .rect: context.addRect(r)
                case .ellipse: context.addEllipse(in: r)
                }
            }
            context.drawPath(using: .eoFill)
        }

        for marker in markers {
            context.setStrokeColor(marker.color.cgColor)
            context.setLineWidth(marker.lineWidth)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            switch marker.kind {
            case .rect(let r):
                context.stroke(cgRect(r, canvasHeight: canvasHeight))
            case .ellipse(let r):
                context.strokeEllipse(in: cgRect(r, canvasHeight: canvasHeight))
            case .freehand(let points):
                guard let first = points.first else { continue }
                context.beginPath()
                context.move(to: cgPoint(first, canvasHeight: canvasHeight))
                for point in points.dropFirst() {
                    context.addLine(to: cgPoint(point, canvasHeight: canvasHeight))
                }
                context.strokePath()
            }
        }

        return context.makeImage() ?? image
    }

    func copyToClipboard() {
        ClipboardExporter.copy(renderedImage())
        statusMessage = "Copiado al portapapeles"
    }

    @discardableResult
    func saveToFile() -> Bool {
        let result = FileExporter.savePNG(renderedImage())
        statusMessage = result ? "Imagen guardada" : "Guardado cancelado"
        return result
    }

    // MARK: - Helpers

    private func rect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }

    private func clamp(_ point: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(point.x, rect.minX), rect.maxX),
            y: min(max(point.y, rect.minY), rect.maxY)
        )
    }

    /// Convierte un rect top-left (UI) a bottom-left (CGContext).
    private func cgRect(_ rect: CGRect, canvasHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: canvasHeight - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    private func cgPoint(_ point: CGPoint, canvasHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: canvasHeight - point.y)
    }
}
