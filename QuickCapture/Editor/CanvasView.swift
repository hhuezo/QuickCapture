//
//  CanvasView.swift
//  QuickCapture
//

import SwiftUI

struct CanvasView: View {
    @Bindable var viewModel: EditorViewModel

    @State private var dragStartImage: CGPoint?
    @State private var activeHandle: CropHandle?
    @State private var selectionAtDragStart: CGRect?
    @State private var lastDragImagePoint: CGPoint?

    private let handleVisualSize: CGFloat = 10
    private let handleHitSize: CGFloat = 18

    var body: some View {
        GeometryReader { geo in
            let fit = fittedImageRect(in: geo.size)

            ZStack {
                Color(nsColor: .windowBackgroundColor)

                Image(decorative: viewModel.image, scale: 1, orientation: .up)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: fit.width, height: fit.height)
                    .overlay {
                        Canvas { context, _ in
                            let imageFrame = CGRect(origin: .zero, size: fit.size)
                            drawSpotlights(in: context, imageFrame: imageFrame)
                            drawMarkers(in: context, imageFrame: imageFrame)
                            drawDraft(in: context, imageFrame: imageFrame)
                            drawSelection(in: context, imageFrame: imageFrame)
                        }
                        .allowsHitTesting(false)
                    }
                    .gesture(canvasDragGesture(imageFrame: fit))
                    .frame(width: fit.width, height: fit.height)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    .onChange(of: viewModel.tool) { _, _ in
                        // Keep crop selection when switching away/back; clear drafts.
                        viewModel.draftFreehand = []
                        if viewModel.tool != .crop {
                            // spotlight/marker create ephemeral selections
                        }
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Gestures

    private func canvasDragGesture(imageFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                let imagePoint = viewToImage(
                    value.location,
                    imageFrame: CGRect(origin: .zero, size: imageFrame.size),
                    imageSize: viewModel.imageSize
                )

                if dragStartImage == nil {
                    beginDrag(at: imagePoint, viewPoint: value.location, imageFrame: imageFrame)
                } else {
                    updateDrag(to: imagePoint)
                }
            }
            .onEnded { _ in
                endDrag()
            }
    }

    private func beginDrag(at imagePoint: CGPoint, viewPoint: CGPoint, imageFrame: CGRect) {
        dragStartImage = imagePoint
        lastDragImagePoint = imagePoint

        switch viewModel.tool {
        case .crop:
            if let selection = viewModel.selection {
                let display = imageToView(selection, imageFrame: CGRect(origin: .zero, size: imageFrame.size), imageSize: viewModel.imageSize)
                if let handle = hitTestHandle(at: viewPoint, displayRect: display) {
                    activeHandle = handle
                    selectionAtDragStart = selection
                    return
                }
                if display.insetBy(dx: -4, dy: -4).contains(viewPoint) {
                    activeHandle = .move
                    selectionAtDragStart = selection
                    return
                }
            }
            activeHandle = nil
            selectionAtDragStart = nil
            viewModel.beginSelection(at: imagePoint)

        case .spotlightRect, .spotlightCircle:
            viewModel.beginSelection(at: imagePoint)

        case .marker:
            switch viewModel.markerShape {
            case .rect, .circle:
                viewModel.beginSelection(at: imagePoint)
            case .freehand:
                viewModel.beginFreehand(at: imagePoint)
            }
        }
    }

    private func updateDrag(to imagePoint: CGPoint) {
        defer { lastDragImagePoint = imagePoint }

        switch viewModel.tool {
        case .crop:
            if let handle = activeHandle, let anchor = selectionAtDragStart {
                if handle == .move {
                    let previous = lastDragImagePoint ?? imagePoint
                    viewModel.moveSelection(by: CGSize(width: imagePoint.x - previous.x, height: imagePoint.y - previous.y))
                } else {
                    viewModel.resizeSelection(handle: handle, to: imagePoint, anchor: anchor)
                }
            } else if let start = dragStartImage {
                viewModel.updateSelection(to: imagePoint, from: start)
            }

        case .spotlightRect, .spotlightCircle:
            if let start = dragStartImage {
                viewModel.updateSelection(to: imagePoint, from: start)
            }

        case .marker:
            switch viewModel.markerShape {
            case .rect, .circle:
                if let start = dragStartImage {
                    viewModel.updateSelection(to: imagePoint, from: start)
                }
            case .freehand:
                viewModel.appendFreehand(imagePoint)
            }
        }
    }

    private func endDrag() {
        switch viewModel.tool {
        case .crop:
            // Keep selection for handle editing; applying is explicit.
            break
        case .spotlightRect, .spotlightCircle:
            viewModel.commitSpotlight()
        case .marker:
            viewModel.commitMarker()
        }

        dragStartImage = nil
        activeHandle = nil
        selectionAtDragStart = nil
        lastDragImagePoint = nil
    }

    private func hitTestHandle(at point: CGPoint, displayRect: CGRect) -> CropHandle? {
        let handles: [(CropHandle, CGPoint)] = [
            (.topLeft, CGPoint(x: displayRect.minX, y: displayRect.minY)),
            (.top, CGPoint(x: displayRect.midX, y: displayRect.minY)),
            (.topRight, CGPoint(x: displayRect.maxX, y: displayRect.minY)),
            (.left, CGPoint(x: displayRect.minX, y: displayRect.midY)),
            (.right, CGPoint(x: displayRect.maxX, y: displayRect.midY)),
            (.bottomLeft, CGPoint(x: displayRect.minX, y: displayRect.maxY)),
            (.bottom, CGPoint(x: displayRect.midX, y: displayRect.maxY)),
            (.bottomRight, CGPoint(x: displayRect.maxX, y: displayRect.maxY))
        ]

        for (handle, center) in handles {
            let hit = CGRect(
                x: center.x - handleHitSize / 2,
                y: center.y - handleHitSize / 2,
                width: handleHitSize,
                height: handleHitSize
            )
            if hit.contains(point) { return handle }
        }
        return nil
    }

    // MARK: - Drawing

    private func drawSpotlights(in context: GraphicsContext, imageFrame: CGRect) {
        guard !viewModel.spotlights.isEmpty else { return }

        var veil = Path(imageFrame)
        for spot in viewModel.spotlights {
            let display = imageToView(spot.rect, imageFrame: imageFrame, imageSize: viewModel.imageSize)
            switch spot.shape {
            case .rect: veil.addRect(display)
            case .ellipse: veil.addEllipse(in: display)
            }
        }
        context.fill(veil, with: .color(.black.opacity(viewModel.veilOpacity)), style: FillStyle(eoFill: true))
    }

    private func drawMarkers(in context: GraphicsContext, imageFrame: CGRect) {
        for marker in viewModel.markers {
            strokeMarker(marker.kind, color: marker.color.color, lineWidth: viewLineWidth(marker.lineWidth, imageFrame: imageFrame), in: context, imageFrame: imageFrame)
        }
    }

    private func drawDraft(in context: GraphicsContext, imageFrame: CGRect) {
        if viewModel.tool == .marker, viewModel.markerShape == .freehand, viewModel.draftFreehand.count >= 2 {
            strokeMarker(
                .freehand(viewModel.draftFreehand),
                color: viewModel.markerColor.color,
                lineWidth: viewLineWidth(viewModel.markerLineWidth, imageFrame: imageFrame),
                in: context,
                imageFrame: imageFrame
            )
        }

        if let selection = viewModel.selection {
            let display = imageToView(selection, imageFrame: imageFrame, imageSize: viewModel.imageSize)
            switch viewModel.tool {
            case .spotlightRect:
                var veil = Path(imageFrame)
                veil.addRect(display)
                context.fill(veil, with: .color(.black.opacity(viewModel.veilOpacity * 0.7)), style: FillStyle(eoFill: true))
                context.stroke(Path(display), with: .color(.white), lineWidth: 1.5)
            case .spotlightCircle:
                var veil = Path(imageFrame)
                veil.addEllipse(in: display)
                context.fill(veil, with: .color(.black.opacity(viewModel.veilOpacity * 0.7)), style: FillStyle(eoFill: true))
                context.stroke(Path(ellipseIn: display), with: .color(.white), lineWidth: 1.5)
            case .marker:
                let width = viewLineWidth(viewModel.markerLineWidth, imageFrame: imageFrame)
                if viewModel.markerShape == .circle {
                    context.stroke(Path(ellipseIn: display), with: .color(viewModel.markerColor.color), lineWidth: width)
                } else if viewModel.markerShape == .rect {
                    context.stroke(Path(display), with: .color(viewModel.markerColor.color), lineWidth: width)
                }
            case .crop:
                break
            }
        }
    }

    private func drawSelection(in context: GraphicsContext, imageFrame: CGRect) {
        guard viewModel.tool == .crop, let selection = viewModel.selection else { return }
        let display = imageToView(selection, imageFrame: imageFrame, imageSize: viewModel.imageSize)

        // Dim outside crop
        var veil = Path(imageFrame)
        veil.addRect(display)
        context.fill(veil, with: .color(.black.opacity(0.45)), style: FillStyle(eoFill: true))

        context.stroke(Path(display), with: .color(.white), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))

        let centers: [CGPoint] = [
            CGPoint(x: display.minX, y: display.minY),
            CGPoint(x: display.midX, y: display.minY),
            CGPoint(x: display.maxX, y: display.minY),
            CGPoint(x: display.minX, y: display.midY),
            CGPoint(x: display.maxX, y: display.midY),
            CGPoint(x: display.minX, y: display.maxY),
            CGPoint(x: display.midX, y: display.maxY),
            CGPoint(x: display.maxX, y: display.maxY)
        ]

        for center in centers {
            let handle = CGRect(
                x: center.x - handleVisualSize / 2,
                y: center.y - handleVisualSize / 2,
                width: handleVisualSize,
                height: handleVisualSize
            )
            context.fill(Path(roundedRect: handle, cornerRadius: 2), with: .color(.white))
            context.stroke(Path(roundedRect: handle, cornerRadius: 2), with: .color(.accentColor), lineWidth: 1)
        }
    }

    private func strokeMarker(
        _ kind: MarkerAnnotation.Kind,
        color: Color,
        lineWidth: CGFloat,
        in context: GraphicsContext,
        imageFrame: CGRect
    ) {
        switch kind {
        case .rect(let rect):
            let display = imageToView(rect, imageFrame: imageFrame, imageSize: viewModel.imageSize)
            context.stroke(Path(display), with: .color(color), lineWidth: lineWidth)
        case .ellipse(let rect):
            let display = imageToView(rect, imageFrame: imageFrame, imageSize: viewModel.imageSize)
            context.stroke(Path(ellipseIn: display), with: .color(color), lineWidth: lineWidth)
        case .freehand(let points):
            guard points.count >= 2 else { return }
            var path = Path()
            let first = imagePointToView(points[0], imageFrame: imageFrame, imageSize: viewModel.imageSize)
            path.move(to: first)
            for point in points.dropFirst() {
                path.addLine(to: imagePointToView(point, imageFrame: imageFrame, imageSize: viewModel.imageSize))
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
    }

    // MARK: - Geometry helpers

    private func fittedImageRect(in container: CGSize) -> CGRect {
        let imageSize = viewModel.imageSize
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: (container.width - w) / 2, y: (container.height - h) / 2, width: w, height: h)
    }

    private func viewToImage(_ point: CGPoint, imageFrame: CGRect, imageSize: CGSize) -> CGPoint {
        let scaleX = imageSize.width / max(imageFrame.width, 1)
        let scaleY = imageSize.height / max(imageFrame.height, 1)
        return CGPoint(
            x: min(max(point.x * scaleX, 0), imageSize.width),
            y: min(max(point.y * scaleY, 0), imageSize.height)
        )
    }

    private func imageToView(_ rect: CGRect, imageFrame: CGRect, imageSize: CGSize) -> CGRect {
        let scaleX = imageFrame.width / max(imageSize.width, 1)
        let scaleY = imageFrame.height / max(imageSize.height, 1)
        return CGRect(
            x: rect.origin.x * scaleX,
            y: rect.origin.y * scaleY,
            width: rect.width * scaleX,
            height: rect.height * scaleY
        )
    }

    private func imagePointToView(_ point: CGPoint, imageFrame: CGRect, imageSize: CGSize) -> CGPoint {
        let scaleX = imageFrame.width / max(imageSize.width, 1)
        let scaleY = imageFrame.height / max(imageSize.height, 1)
        return CGPoint(x: point.x * scaleX, y: point.y * scaleY)
    }

    private func viewLineWidth(_ imageWidth: CGFloat, imageFrame: CGRect) -> CGFloat {
        let scale = imageFrame.width / max(viewModel.imageSize.width, 1)
        return max(1, imageWidth * scale)
    }
}
