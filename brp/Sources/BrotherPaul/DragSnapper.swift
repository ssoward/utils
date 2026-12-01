import AppKit

/// Global mouse monitor that snaps the focused window when the user drops a
/// window-drag at a screen edge or corner.
///
/// Heuristic: on left-mouse-down we capture the focused window's AX frame.
/// While the mouse is dragged we check whether that window has moved more
/// than `moveThreshold` pixels; once it has, the gesture is a window drag and
/// a blue preview outline follows the cursor's snap zone. On left-mouse-up we
/// snap to the zone under the cursor and hide the preview.
final class DragSnapper {

    private var monitor: Any?
    private var dragStartWindowOrigin: CGPoint?
    private var isWindowDrag = false
    private var lastDragCheck: TimeInterval = 0
    private let moveThreshold: CGFloat = 8
    /// AX queries cross a process boundary; don't run one on every drag event.
    private let dragCheckInterval: TimeInterval = 1.0 / 30.0
    private let overlay = SnapPreviewOverlay()

    func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            guard let self = self else { return }
            switch event.type {
            case .leftMouseDown:    self.onMouseDown()
            case .leftMouseDragged: self.onMouseDragged()
            case .leftMouseUp:      self.onMouseUp()
            default: break
            }
        }
    }

    func uninstall() {
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
        reset()
    }

    private func reset() {
        dragStartWindowOrigin = nil
        isWindowDrag = false
        lastDragCheck = 0
        overlay.hide()
    }

    private func onMouseDown() {
        reset()
        dragStartWindowOrigin = WindowSnapper.focusedWindowAXFrame()?.origin
    }

    private func onMouseDragged() {
        guard dragStartWindowOrigin != nil else { return }

        if !isWindowDrag {
            let now = ProcessInfo.processInfo.systemUptime
            guard now - lastDragCheck >= dragCheckInterval else { return }
            lastDragCheck = now
            isWindowDrag = windowHasMoved()
            guard isWindowDrag else { return }
        }

        if let (zone, screen) = zoneUnderCursor() {
            overlay.show(at: zone.frame(in: screen))
        } else {
            overlay.hide()
        }
    }

    private func onMouseUp() {
        defer { reset() }
        guard dragStartWindowOrigin != nil,
              isWindowDrag || windowHasMoved(),
              let (zone, _) = zoneUnderCursor() else { return }

        DispatchQueue.main.async {
            WindowSnapper.snap(to: zone)
        }
    }

    private func windowHasMoved() -> Bool {
        guard let start = dragStartWindowOrigin,
              let frame = WindowSnapper.focusedWindowAXFrame() else { return false }
        let dx = abs(frame.origin.x - start.x)
        let dy = abs(frame.origin.y - start.y)
        return dx + dy >= moveThreshold
    }

    private func zoneUnderCursor() -> (SnapZone, NSScreen)? {
        let cursor = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSPointInRect(cursor, $0.frame) })
                       ?? NSScreen.main,
              let zone = SnapZone.zoneForCursor(cursor, on: screen) else { return nil }
        return (zone, screen)
    }
}
