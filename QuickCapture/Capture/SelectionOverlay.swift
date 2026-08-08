//
//  SelectionOverlay.swift
//  QuickCapture
//

import AppKit

/// Borderless windows cannot become key by default; without this Escape never works.
private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class SelectionOverlayController {
    private var windows: [OverlayWindow] = []
    private var onComplete: ((CGRect?) -> Void)?
    private var localKeyMonitor: Any?

    func present(onComplete: @escaping (CGRect?) -> Void) {
        dismiss()
        self.onComplete = onComplete
        installEscapeMonitor()

        for screen in NSScreen.screens {
            let window = OverlayWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.isReleasedWhenClosed = false
            window.level = .modalPanel
            // Nearly transparent but NOT fully clear — fully clear windows ignore mouse hits.
            window.backgroundColor = NSColor.black.withAlphaComponent(0.01)
            window.isOpaque = false
            window.hasShadow = false
            window.ignoresMouseEvents = false
            window.acceptsMouseMovedEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

            let view = SelectionOverlayNSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.screenFrame = screen.frame
            view.onCancel = { [weak self] in
                self?.finish(with: nil)
            }
            view.onSelect = { [weak self] rect in
                self?.finish(with: rect)
            }
            window.contentView = view
            window.setFrame(screen.frame, display: true)
            window.makeKeyAndOrderFront(nil)
            windows.append(window)
        }

        windows.first?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func dismiss() {
        removeEscapeMonitor()
        windows.forEach { window in
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
    }

    private func finish(with rect: CGRect?) {
        let completion = onComplete
        onComplete = nil
        dismiss()
        completion?(rect)
    }

    private func installEscapeMonitor() {
        removeEscapeMonitor()
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                DispatchQueue.main.async {
                    self?.finish(with: nil)
                }
                return nil
            }
            return event
        }
    }

    private func removeEscapeMonitor() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}

private final class SelectionOverlayNSView: NSView {
    var screenFrame: CGRect = .zero
    var onCancel: (() -> Void)?
    var onSelect: ((CGRect) -> Void)?

    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?
    private let chromeHeight: CGFloat = 88

    private lazy var cancelButton: NSButton = {
        let button = NSButton(title: "Cancelar", target: self, action: #selector(cancelTapped))
        button.bezelStyle = .rounded
        button.contentTintColor = .white
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor.systemRed.cgColor
        button.layer?.cornerRadius = 6
        return button
    }()

    private lazy var hintLabel: NSTextField = {
        let label = NSTextField(labelWithString: "Arrastra para seleccionar un área · Esc para cancelar")
        label.textColor = .white
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.backgroundColor = .clear
        label.isBezeled = false
        return label
    }()

    private lazy var sizeLabel: NSTextField = {
        let label = NSTextField(labelWithString: "")
        label.textColor = .white
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.backgroundColor = NSColor.black.withAlphaComponent(0.7)
        label.isBezeled = false
        label.isHidden = true
        label.alignment = .center
        label.wantsLayer = true
        label.layer?.cornerRadius = 4
        return label
    }()

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
        addSubview(hintLabel)
        addSubview(cancelButton)
        addSubview(sizeLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        layoutChrome()
    }

    override func layout() {
        super.layout()
        layoutChrome()
    }

    private func layoutChrome() {
        let hintSize = hintLabel.intrinsicContentSize
        let buttonSize = cancelButton.intrinsicContentSize
        let totalWidth = hintSize.width + 16 + max(buttonSize.width + 24, 90)
        let x = (bounds.width - totalWidth) / 2
        let y: CGFloat = 36

        hintLabel.frame = CGRect(x: x, y: y + 4, width: hintSize.width, height: hintSize.height)
        cancelButton.frame = CGRect(
            x: x + hintSize.width + 16,
            y: y,
            width: max(buttonSize.width + 24, 90),
            height: 28
        )
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if point.y < chromeHeight, cancelButton.frame.insetBy(dx: -8, dy: -8).contains(point) {
            return
        }
        if point.y < chromeHeight {
            // Ignore presses on the top instruction strip.
            return
        }
        dragStart = point
        dragCurrent = point
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragStart != nil else { return }
        dragCurrent = convert(event.locationInWindow, from: nil)
        updateSizeLabel()
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = dragStart else { return }
        let end = convert(event.locationInWindow, from: nil)
        dragCurrent = end

        let local = normalizedRect(from: start, to: end)
        dragStart = nil
        dragCurrent = nil
        sizeLabel.isHidden = true
        needsDisplay = true

        guard local.width > 2, local.height > 2 else { return }

        // View is flipped (top-left). Convert to AppKit global (bottom-left).
        let appKitRect = CGRect(
            x: screenFrame.origin.x + local.origin.x,
            y: screenFrame.origin.y + (bounds.height - local.origin.y - local.height),
            width: local.width,
            height: local.height
        )
        onSelect?(appKitRect)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.35).setFill()
        dirtyRect.fill()

        guard let start = dragStart, let current = dragCurrent else { return }
        let selection = normalizedRect(from: start, to: current)
        guard selection.width > 1, selection.height > 1 else { return }

        // Clear the selection hole so the desktop shows through faintly.
        if let context = NSGraphicsContext.current?.cgContext {
            context.saveGState()
            context.setBlendMode(.clear)
            context.fill(selection)
            context.restoreGState()
        }

        NSColor.white.setStroke()
        let border = NSBezierPath(rect: selection.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1.5
        border.stroke()
    }

    private func normalizedRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        let x = min(start.x, end.x)
        let y = min(start.y, end.y)
        let w = abs(end.x - start.x)
        let h = abs(end.y - start.y)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func updateSizeLabel() {
        guard let start = dragStart, let current = dragCurrent else {
            sizeLabel.isHidden = true
            return
        }
        let selection = normalizedRect(from: start, to: current)
        guard selection.width > 2, selection.height > 2 else {
            sizeLabel.isHidden = true
            return
        }
        sizeLabel.stringValue = "  \(Int(selection.width)) × \(Int(selection.height))  "
        sizeLabel.sizeToFit()
        let labelSize = sizeLabel.frame.size
        let x = selection.midX - labelSize.width / 2
        let y = max(8, selection.minY - labelSize.height - 8)
        sizeLabel.frame = CGRect(x: x, y: y, width: labelSize.width, height: labelSize.height)
        sizeLabel.isHidden = false
    }

    @objc private func cancelTapped() {
        onCancel?()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Point is in superview coordinates. Always claim hits so clicks never fall through.
        guard !isHidden, frame.contains(point) else { return nil }
        let local = convert(point, from: superview)
        if cancelButton.frame.contains(local) {
            return cancelButton
        }
        return self
    }
}
