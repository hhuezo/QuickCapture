//
//  QuickCaptureApp.swift
//  QuickCapture
//

import AppKit
import SwiftUI

@main
struct QuickCaptureApp: App {
    @State private var coordinator = CaptureCoordinator.shared

    init() {
        HotKeyManager.shared.registerDefaults(
            regionHandler: {
                CaptureCoordinator.shared.startCapture()
            },
            fullScreenHandler: {
                CaptureCoordinator.shared.startFullScreenCapture()
            }
        )
    }

    var body: some Scene {
        MenuBarExtra("QuickCapture", systemImage: "camera.viewfinder") {
            CaptureMenuContent(coordinator: coordinator)
        }
    }
}

private struct CaptureMenuContent: View {
    let coordinator: CaptureCoordinator
    @State private var launchAtLogin = LaunchAtLoginService.isEnabled
    @State private var launchAtLoginError: String?

    private var displays: [CaptureDisplay] {
        ScreenCaptureService.availableDisplays()
    }

    var body: some View {
        Button("Capturar región") {
            coordinator.startCapture()
        }
        .keyboardShortcut("2", modifiers: [.command, .shift])

        if displays.count > 1 {
            Button("Capturar pantalla bajo el cursor") {
                coordinator.startFullScreenCapture()
            }
            .keyboardShortcut("3", modifiers: [.command, .shift])

            Divider()

            Text("Elegir pantalla")
                .foregroundStyle(.secondary)

            ForEach(displays) { display in
                Button(display.menuTitle) {
                    coordinator.startDisplayCapture(displayID: display.id)
                }
            }
        } else if let only = displays.first {
            Button("Capturar pantalla") {
                coordinator.startDisplayCapture(displayID: only.id)
            }
            .keyboardShortcut("3", modifiers: [.command, .shift])
        }

        Divider()

        Toggle("Abrir al iniciar sesión", isOn: Binding(
            get: { launchAtLogin },
            set: { newValue in
                let ok = LaunchAtLoginService.setEnabled(newValue)
                launchAtLogin = LaunchAtLoginService.isEnabled
                if ok {
                    launchAtLoginError = nil
                } else {
                    launchAtLoginError = "No se pudo cambiar. Revisa Ajustes → Generales → Ítems de inicio."
                    LaunchAtLoginService.openLoginItemsSettings()
                }
            }
        ))
        .help("Opcional: inicia QuickCapture automáticamente cuando inicies sesión en el Mac.")

        if let launchAtLoginError {
            Text(launchAtLoginError)
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(3)
        }

        Text(LaunchAtLoginService.statusDescription)
            .foregroundStyle(.secondary)

        Divider()

        Button("Abrir permiso de pantalla…") {
            ScreenCaptureService.openScreenRecordingSettings()
        }

        Button("Ajustes de inicio de sesión…") {
            LaunchAtLoginService.openLoginItemsSettings()
        }

        Divider()

        Text(ScreenCaptureService.hasScreenRecordingPermission()
             ? "Permiso captura: concedido"
             : "Permiso captura: pendiente")
            .foregroundStyle(.secondary)

        Text(displays.count > 1
             ? "Atajos: ⌘⇧2 región · ⌘⇧3 bajo cursor"
             : "Atajos: ⌘⇧2 región · ⌘⇧3 pantalla")
            .foregroundStyle(.secondary)

        Divider()

        Button("Salir") {
            HotKeyManager.shared.unregister()
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
