//
//  EditorView.swift
//  QuickCapture
//

import SwiftUI

struct EditorView: View {
    @Bindable var viewModel: EditorViewModel
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ToolbarView(viewModel: viewModel, onClose: onClose)
            Divider()
            CanvasView(viewModel: viewModel)
            Divider()
            HStack {
                Text(viewModel.statusMessage ?? "1 Recortar · 2/3 Fondo · 4 Resaltador · ⌘Z deshacer · ⌘C copiar · ⌘S guardar · Esc cerrar")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(viewModel.imageSize.width)) × \(Int(viewModel.imageSize.height)) px")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(minWidth: 1280, minHeight: 640)
        .background(Color(nsColor: .windowBackgroundColor))
        .onExitCommand {
            onClose()
        }
        .focusable()
        .onKeyPress(.return) {
            if viewModel.tool == .crop {
                viewModel.applyCrop()
                return .handled
            }
            return .ignored
        }
        .background(
            Button("Deshacer") { viewModel.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .opacity(0)
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        )
    }
}
