//
//  ScreenCaptureService.swift
//  QuickCapture
//

import AppKit
import CoreGraphics
import ScreenCaptureKit

enum ScreenCaptureError: Error {
    case noPermission
    case noDisplay
    case captureFailed
}

struct CaptureDisplay: Identifiable, Hashable {
    let id: CGDirectDisplayID
    let name: String
    let frame: CGRect
    let isMain: Bool
    let index: Int
    let pixelSize: CGSize
    let scaleFactor: CGFloat

    var menuTitle: String {
        let size = "\(Int(pixelSize.width))×\(Int(pixelSize.height)) px"
        if isMain {
            return "\(name) (principal) · \(size)"
        }
        return "\(name) · \(size)"
    }
}

enum ScreenCaptureService {
    /// Available screens for capture menus.
    static func availableDisplays() -> [CaptureDisplay] {
        let mainID = NSScreen.main.flatMap { screenDisplayID($0) }
        return NSScreen.screens.enumerated().compactMap { index, screen in
            guard let id = screenDisplayID(screen) else { return nil }
            let scale = screen.backingScaleFactor
            return CaptureDisplay(
                id: id,
                name: screen.localizedName.isEmpty ? "Pantalla \(index + 1)" : screen.localizedName,
                frame: screen.frame,
                isMain: id == mainID,
                index: index,
                pixelSize: CGSize(
                    width: screen.frame.width * scale,
                    height: screen.frame.height * scale
                ),
                scaleFactor: scale
            )
        }
    }

    private static func screenDisplayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return CGDirectDisplayID(number.uint32Value)
    }

    private static func nsScreen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { screenDisplayID($0) == displayID }
    }

    /// Pixel scale for an SCDisplay (Retina = 2, etc.).
    private static func scaleFactor(for display: SCDisplay) -> CGFloat {
        if let screen = nsScreen(for: display.displayID) {
            return max(screen.backingScaleFactor, 1)
        }
        let fromSC = CGFloat(display.width) / max(display.frame.width, 1)
        return max(fromSC, 1)
    }

    static func hasScreenRecordingPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    static func verifyPermission() async -> Bool {
        guard CGPreflightScreenCaptureAccess() else { return false }
        do {
            _ = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    static func requestScreenRecordingPermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func openScreenRecordingSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
            "x-apple.systempreferences:com.apple.Settings.PrivacySecurity.extension?Privacy_ScreenCapture",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture"
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    static func captureFullScreen() async throws -> CGImage {
        let screen = screenUnderMouse() ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { throw ScreenCaptureError.noDisplay }
        return try await captureRegion(screen.frame)
    }

    static func captureDisplay(id: CGDirectDisplayID) async throws -> CGImage {
        guard let display = availableDisplays().first(where: { $0.id == id }) else {
            throw ScreenCaptureError.noDisplay
        }
        return try await captureRegion(display.frame)
    }

    private static func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
    }

    /// Captures a region in AppKit global coordinates (origin bottom-left of primary screen)
    /// at the display's native Retina pixel resolution.
    static func captureRegion(_ appKitRect: CGRect) async throws -> CGImage {
        guard await verifyPermission() else {
            throw ScreenCaptureError.noPermission
        }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)

        guard let display = content.displays.first(where: { $0.frame.intersects(appKitRect) })
                ?? content.displays.first else {
            throw ScreenCaptureError.noDisplay
        }

        let intersection = appKitRect.intersection(display.frame)
        guard intersection.width >= 1, intersection.height >= 1 else {
            throw ScreenCaptureError.captureFailed
        }

        let scale = scaleFactor(for: display)

        // Capturar el display completo a resolución nativa y luego recortar:
        // más nítido que pedir un sourceRect escalado (evita downscale interno).
        let fullImage = try await captureDisplayNative(display, scale: scale)

        let isFullDisplay =
            abs(intersection.width - display.frame.width) < 1
            && abs(intersection.height - display.frame.height) < 1
            && abs(intersection.minX - display.frame.minX) < 1
            && abs(intersection.minY - display.frame.minY) < 1

        if isFullDisplay {
            return fullImage
        }

        let localX = intersection.origin.x - display.frame.origin.x
        let localYFromBottom = intersection.origin.y - display.frame.origin.y
        // Top-left point space within the display.
        let pointRect = CGRect(
            x: localX,
            y: display.frame.height - localYFromBottom - intersection.height,
            width: intersection.width,
            height: intersection.height
        )

        var pixelRect = CGRect(
            x: (pointRect.origin.x * scale).rounded(.down),
            y: (pointRect.origin.y * scale).rounded(.down),
            width: (pointRect.width * scale).rounded(.up),
            height: (pointRect.height * scale).rounded(.up)
        ).integral

        let bounds = CGRect(x: 0, y: 0, width: fullImage.width, height: fullImage.height)
        pixelRect = pixelRect.intersection(bounds)
        guard pixelRect.width >= 1, pixelRect.height >= 1,
              let cropped = fullImage.cropping(to: pixelRect) else {
            throw ScreenCaptureError.captureFailed
        }
        return cropped
    }

    private static func captureDisplayNative(_ display: SCDisplay, scale: CGFloat) async throws -> CGImage {
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let configuration = SCStreamConfiguration()

        // Prefer SCDisplay pixel size; fall back to frame × backing scale.
        let pixelWidth = max(display.width, Int((display.frame.width * scale).rounded()))
        let pixelHeight = max(display.height, Int((display.frame.height * scale).rounded()))

        configuration.width = pixelWidth
        configuration.height = pixelHeight
        configuration.showsCursor = false
        configuration.scalesToFit = false
        configuration.captureResolution = .best
        // BGRA nativo evita conversiones que suavizan el resultado.
        configuration.pixelFormat = kCVPixelFormatType_32BGRA

        do {
            return try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: configuration
            )
        } catch {
            throw ScreenCaptureError.captureFailed
        }
    }
}
