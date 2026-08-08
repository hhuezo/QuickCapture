//
//  LaunchAtLoginService.swift
//  QuickCapture
//

import AppKit
import Foundation
import ServiceManagement

enum LaunchAtLoginService {
    /// Whether the app is currently registered to open at login.
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled:
            return "Inicio automático: activado"
        case .notRegistered:
            return "Inicio automático: desactivado"
        case .notFound:
            return "Inicio automático: no disponible"
        case .requiresApproval:
            return "Inicio automático: pendiente de aprobación en Ajustes"
        @unknown default:
            return "Inicio automático: desconocido"
        }
    }

    /// Enables or disables launch at login. Returns false if the change failed.
    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }

    static func openLoginItemsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
