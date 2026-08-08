//
//  CaptureCoordinator.swift
//  QuickCapture
//

import AppKit
import SwiftUI

@MainActor
@Observable
final class CaptureCoordinator {
    static let shared = CaptureCoordinator()

    private let overlay = SelectionOverlayController()
    private var editorWindow: NSWindow?
    private var isCapturing = false

    private init() {}

    func startCapture() {
        guard !isCapturing else { return }
        isCapturing = true

        Task { @MainActor in
            guard await self.ensurePermission() else { return }

            self.overlay.present { [weak self] rect in
                guard let self else { return }

                guard let rect else {
                    self.isCapturing = false
                    return
                }

                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(60))
                    await self.finishCapture {
                        try await ScreenCaptureService.captureRegion(rect)
                    }
                }
            }
        }
    }

    func startFullScreenCapture() {
        guard !isCapturing else { return }
        isCapturing = true

        Task { @MainActor in
            guard await self.ensurePermission() else { return }
            // Small delay so the menu bar extra closes before the shot.
            try? await Task.sleep(for: .milliseconds(120))
            await self.finishCapture {
                try await ScreenCaptureService.captureFullScreen()
            }
        }
    }

    func startDisplayCapture(displayID: CGDirectDisplayID) {
        guard !isCapturing else { return }
        isCapturing = true

        Task { @MainActor in
            guard await self.ensurePermission() else { return }
            try? await Task.sleep(for: .milliseconds(120))
            await self.finishCapture {
                try await ScreenCaptureService.captureDisplay(id: displayID)
            }
        }
    }

    private func ensurePermission() async -> Bool {
        let allowed = await ScreenCaptureService.verifyPermission()
        guard allowed else {
            isCapturing = false
            showPermissionAlert(requestAccess: !ScreenCaptureService.hasScreenRecordingPermission())
            return false
        }
        return true
    }

    private func finishCapture(_ capture: () async throws -> CGImage) async {
        guard await ScreenCaptureService.verifyPermission() else {
            isCapturing = false
            showPermissionAlert(requestAccess: false)
            return
        }

        do {
            let image = try await capture()
            openEditor(with: image)
        } catch ScreenCaptureError.noPermission {
            showPermissionAlert(requestAccess: false)
        } catch {
            showCaptureFailedAlert()
        }
        isCapturing = false
    }

    func openEditor(with image: CGImage) {
        let viewModel = EditorViewModel(image: image)
        let rootView = EditorView(viewModel: viewModel) { [weak self] in
            self?.closeEditor()
        }

        let hosting = NSHostingController(rootView: rootView)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1400, height: 820),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "QuickCapture"
        window.contentViewController = hosting
        window.minSize = NSSize(width: 1280, height: 640)
        window.setContentSize(NSSize(width: 1400, height: 820))
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        editorWindow?.close()
        editorWindow = window
    }

    func closeEditor() {
        editorWindow?.close()
        editorWindow = nil
    }

    private func showPermissionAlert(requestAccess: Bool) {
        overlay.dismiss()

        let alert = NSAlert()
        alert.messageText = "Permiso de captura requerido"
        alert.informativeText = """
        QuickCapture no puede capturar la pantalla sin el permiso de Grabación de pantalla.

        1. Pulsa “Abrir Ajustes”
        2. Activa QuickCapture en Privacidad y seguridad → Grabación de pantalla
        3. Vuelve a intentar la captura
        """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Abrir Ajustes")
        if requestAccess {
            alert.addButton(withTitle: "Solicitar permiso")
        }
        alert.addButton(withTitle: "Cancelar")

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()

        switch response {
        case .alertFirstButtonReturn:
            ScreenCaptureService.openScreenRecordingSettings()
        case .alertSecondButtonReturn where requestAccess:
            _ = ScreenCaptureService.requestScreenRecordingPermission()
            // After the system prompt, send the user to Settings to confirm the toggle.
            ScreenCaptureService.openScreenRecordingSettings()
        default:
            break
        }
    }

    private func showCaptureFailedAlert() {
        let alert = NSAlert()
        alert.messageText = "No se pudo capturar"
        alert.informativeText = "La captura falló. Comprueba el permiso de Grabación de pantalla e inténtalo de nuevo."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
