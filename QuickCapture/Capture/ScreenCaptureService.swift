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

    var menuTitle: String {
        let size = "\(Int(frame.width))×\(Int(frame.height))"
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
            return CaptureDisplay(
                id: id,
                name: screen.localizedName.isEmpty ? "Pantalla \(index + 1)" : screen.localizedName,
                frame: screen.frame,
                isMain: id == mainID,
                index: index
            )
        }
    }

    private static func screenDisplayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return CGDirectDisplayID(number.uint32Value)
    }
    /// Returns true only when Screen Recording is already granted.
    /// Does not show any UI or system prompt.
    static func hasScreenRecordingPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Confirms permission with a lightweight ScreenCaptureKit probe.
    /// Never presents the capture overlay; may briefly touch SC APIs.
    static func verifyPermission() async -> Bool {
        guard CGPreflightScreenCaptureAccess() else { return false }
        do {
            _ = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            return true
        } catch {
            return false
        }
    }

    /// Asks the system for Screen Recording access if needed.
    /// Call only from an alert flow — never under a fullscreen overlay.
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

    /// Captures the full screen under the mouse, or the main screen as fallback.
    static func captureFullScreen() async throws -> CGImage {
        let screen = screenUnderMouse() ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { throw ScreenCaptureError.noDisplay }
        return try await captureRegion(screen.frame)
    }

    /// Captures a specific display by id.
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

    /// Captures a region expressed in AppKit global coordinates (origin bottom-left of primary screen).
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

        let scaleX = CGFloat(display.width) / display.frame.width
        let scaleY = CGFloat(display.height) / display.frame.height

        // sourceRect uses points with origin at the top-left of the display.
        let localX = intersection.origin.x - display.frame.origin.x
        let localYFromBottom = intersection.origin.y - display.frame.origin.y
        let sourceRect = CGRect(
            x: localX,
            y: display.frame.height - localYFromBottom - intersection.height,
            width: intersection.width,
            height: intersection.height
        )

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = sourceRect
        configuration.width = max(1, Int(intersection.width * scaleX))
        configuration.height = max(1, Int(intersection.height * scaleY))
        configuration.showsCursor = false
        configuration.captureResolution = .best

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
