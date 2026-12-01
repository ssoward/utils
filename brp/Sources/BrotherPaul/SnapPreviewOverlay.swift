import AppKit

/// Translucent blue outline shown while a window is being dragged, marking
/// where it will land if the user releases the mouse in the current zone.
final class SnapPreviewOverlay {

    private var panel: NSPanel?
    private var currentFrame: CGRect?

    /// Show (or move) the outline to `frame`, in Cocoa screen coordinates.
    func show(at frame: CGRect) {
        guard frame != currentFrame else { return }
        let panel = self.panel ?? makePanel()
        self.panel = panel

        // Inset slightly so the outline reads as a target, not a window edge.
        let target = frame.insetBy(dx: 6, dy: 6)
        if currentFrame == nil {
            panel.setFrame(target, display: true)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                panel.animator().alphaValue = 1
            }
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                panel.animator().setFrame(target, display: true)
            }
        }
        currentFrame = frame
    }

    func hide() {
        guard let panel = panel, currentFrame != nil else { return }
        currentFrame = nil
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        // Above normal windows, so it sits over the window being dragged.
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let view = NSView()
        view.wantsLayer = true
        if let layer = view.layer {
            let blue = NSColor.systemBlue
            layer.backgroundColor = blue.withAlphaComponent(0.18).cgColor
            layer.borderColor = blue.withAlphaComponent(0.9).cgColor
            layer.borderWidth = 4
            layer.cornerRadius = 12
        }
        panel.contentView = view
        return panel
    }
}
