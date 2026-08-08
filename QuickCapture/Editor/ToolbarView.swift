//
//  ToolbarView.swift
//  QuickCapture
//

import SwiftUI

struct ToolbarView: View {
    @Bindable var viewModel: EditorViewModel
    var onClose: () -> Void

    private let swatches: [RGBAColor] = [.yellow, .red, .blue, .green, .white, .black]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Herramienta")
                    .foregroundStyle(.secondary)

                ForEach(EditorTool.allCases) { tool in
                    Button {
                        viewModel.tool = tool
                    } label: {
                        Label(tool.title, systemImage: tool.systemImage)
                    }
                    .buttonStyle(.bordered)
                    .tint(viewModel.tool == tool ? .accentColor : nil)
                    .keyboardShortcut(shortcut(for: tool), modifiers: [])
                    .help(help(for: tool))
                }

                Spacer(minLength: 8)

                Button {
                    viewModel.copyToClipboard()
                } label: {
                    Label("Copiar", systemImage: "doc.on.clipboard")
                }
                .keyboardShortcut("c", modifiers: .command)

                Button {
                    viewModel.saveToFile()
                } label: {
                    Label("Guardar", systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("s", modifiers: .command)

                Button {
                    onClose()
                } label: {
                    Label("Cerrar", systemImage: "xmark")
                }
                .keyboardShortcut(.escape, modifiers: [])
            }

            HStack(spacing: 12) {
                Button("Aplicar recorte") {
                    viewModel.applyCrop()
                }
                .keyboardShortcut(.return, modifiers: [])
                .disabled(viewModel.selection == nil || viewModel.tool != .crop)
                .help("Ajusta el marco con las asas y pulsa Aplicar recorte")

                Button("Deshacer") {
                    viewModel.undo()
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!viewModel.canUndo)
                .help("Deshacer la última modificación (⌘Z)")

                Divider().frame(height: 18)

                Text("Oscuridad fondo")
                    .foregroundStyle(.secondary)
                Slider(value: $viewModel.veilOpacity, in: 0.2...0.9)
                    .frame(width: 100)
                    .help("Oscuridad del velo en Fondo □ / Fondo ○")

                Spacer()
            }

            // Controles del resaltador siempre visibles
            HStack(spacing: 12) {
                Text("Resaltador")
                    .foregroundStyle(.secondary)

                ForEach(MarkerShape.allCases) { shape in
                    Button {
                        viewModel.tool = .marker
                        viewModel.markerShape = shape
                    } label: {
                        Label(shape.title, systemImage: shape.systemImage)
                    }
                    .buttonStyle(.bordered)
                    .tint(viewModel.tool == .marker && viewModel.markerShape == shape ? .accentColor : nil)
                }

                Divider().frame(height: 18)

                Text("Color")
                    .foregroundStyle(.secondary)

                ForEach(Array(swatches.enumerated()), id: \.offset) { _, swatch in
                    Button {
                        viewModel.tool = .marker
                        viewModel.markerColor = swatch
                    } label: {
                        Circle()
                            .fill(swatch.color)
                            .frame(width: 18, height: 18)
                            .overlay {
                                Circle().strokeBorder(
                                    viewModel.markerColor == swatch ? Color.accentColor : Color.secondary.opacity(0.4),
                                    lineWidth: viewModel.markerColor == swatch ? 2 : 1
                                )
                            }
                    }
                    .buttonStyle(.plain)
                }

                ColorPicker(
                    "",
                    selection: Binding(
                        get: { viewModel.markerColor.color },
                        set: { viewModel.markerColor = RGBAColor($0); viewModel.tool = .marker }
                    ),
                    supportsOpacity: false
                )
                .labelsHidden()
                .frame(width: 28)

                Divider().frame(height: 18)

                Text("Grosor \(Int(viewModel.markerLineWidth))")
                    .foregroundStyle(.secondary)
                    .frame(width: 78, alignment: .leading)
                Slider(value: $viewModel.markerLineWidth, in: 1...24, step: 1)
                    .frame(width: 120)
                    .onChange(of: viewModel.markerLineWidth) { _, _ in
                        viewModel.tool = .marker
                    }

                Spacer()

                Text(hintText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: 280, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var hintText: String {
        switch viewModel.tool {
        case .crop:
            return "Arrastra para crear el marco. Mueve el área o usa las asas de esquinas y lados."
        case .spotlightRect:
            return "Arrastra un rectángulo: esa zona queda clara y el resto oscuro."
        case .spotlightCircle:
            return "Arrastra un círculo: esa zona queda clara y el resto oscuro."
        case .marker:
            switch viewModel.markerShape {
            case .rect: return "Arrastra un cuadrado/rectángulo con el color y grosor elegidos."
            case .circle: return "Arrastra un círculo con el color y grosor elegidos."
            case .freehand: return "Dibuja a mano alzada con el mouse."
            }
        }
    }

    private func shortcut(for tool: EditorTool) -> KeyEquivalent {
        switch tool {
        case .crop: return "1"
        case .spotlightRect: return "2"
        case .spotlightCircle: return "3"
        case .marker: return "4"
        }
    }

    private func help(for tool: EditorTool) -> String {
        switch tool {
        case .crop: return "Recortar con asas en esquinas y lados"
        case .spotlightRect: return "Oscurecer todo excepto un rectángulo"
        case .spotlightCircle: return "Oscurecer todo excepto un círculo"
        case .marker: return "Dibujar figuras o trazos con color"
        }
    }
}
