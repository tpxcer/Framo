import AppKit
import LocalShotCore

@MainActor
final class WindowSelectionOverlayController {
    private struct SelectableWindow {
        let candidate: WindowCaptureCandidate
        let appKitFrame: CGRect
    }

    private var panels: [NSPanel] = []
    private var overlayViews: [WindowSelectionOverlayView] = []
    private var selectableWindows: [SelectableWindow] = []
    private var keyMonitor: Any?
    private var appObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isClosingPanels = false
    private var overlayGeneration: UInt64 = 0
    private var completion: ((CGWindowID?) -> Void)?

    var hasActiveOverlay: Bool {
        !panels.isEmpty
    }

    var hasVisiblePanel: Bool {
        panels.contains { $0.isVisible }
    }

    func begin(
        candidates: [WindowCaptureCandidate],
        backgroundImages: [CGDirectDisplayID: CGImage] = [:],
        initialPointerLocation: CGPoint? = nil,
        tracksPointer: Bool = true,
        completion: @escaping (CGWindowID?) -> Void
    ) {
        if self.completion != nil || !panels.isEmpty {
            finish(with: nil)
        }
        overlayGeneration &+= 1
        let currentGeneration = overlayGeneration
        self.completion = completion

        let primaryScreenHeight = NSScreen.screens
            .first(where: { abs($0.frame.minX) < 0.5 && abs($0.frame.minY) < 0.5 })?
            .frame.height ?? NSScreen.screens.first?.frame.height ?? 0
        selectableWindows = candidates.map {
            SelectableWindow(
                candidate: $0,
                appKitFrame: ScreenCoordinateConverter.appKitWindowRect(
                    fromScreenCaptureKitFrame: $0.frame,
                    primaryScreenHeight: primaryScreenHeight
                )
            )
        }

        for screen in NSScreen.screens {
            let panel = WindowSelectionPanel(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            panel.level = .screenSaver
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.acceptsMouseMovedEvents = true

            let view = WindowSelectionOverlayView(
                frame: CGRect(origin: .zero, size: screen.frame.size),
                screenFrame: screen.frame,
                backgroundImage: screen.localShotDisplayID.flatMap { backgroundImages[$0] }
            )
            if tracksPointer {
                view.onPointerMoved = { [weak self] point in
                    self?.updateHighlight(at: point)
                }
            }
            view.onSelect = { [weak self] windowID in
                self?.selectHighlightedWindow(id: windowID)
            }
            view.onCancel = { [weak self] in
                self?.finish(with: nil)
            }
            panel.contentView = view
            panels.append(panel)
            overlayViews.append(view)
            panel.orderFrontRegardless()
        }

        guard !panels.isEmpty else {
            finish(with: nil)
            return
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self, self.overlayGeneration == currentGeneration else {
                return event
            }
            if let eventWindow = event.window,
               !self.panels.contains(where: { $0 === eventWindow }) {
                return event
            }
            if event.type == .rightMouseDown {
                self.finish(with: nil)
                return nil
            }
            if event.type == .keyDown, event.keyCode == 53 {
                self.finish(with: nil)
                return nil
            }
            return event
        }

        NSApp.activate(ignoringOtherApps: true)
        let targetPanel = panels.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? panels.first
        targetPanel?.makeKey()
        targetPanel?.makeFirstResponder(targetPanel?.contentView)
        updateHighlight(at: initialPointerLocation ?? NSEvent.mouseLocation)
        installLifecycleObservers(generation: currentGeneration)
    }

    func cancel() {
        finish(with: nil)
    }

    private func installLifecycleObservers(generation: UInt64) {
        removeLifecycleObservers()
        let center = NotificationCenter.default
        let cancelIfCurrent: @Sendable () -> Void = { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.overlayGeneration == generation else {
                    return
                }
                self.finish(with: nil)
            }
        }

        appObservers.append(center.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: NSApp,
            queue: .main
        ) { _ in
            cancelIfCurrent()
        })
        appObservers.append(center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { _ in
            cancelIfCurrent()
        })
        for panel in panels {
            appObservers.append(center.addObserver(
                forName: NSWindow.willCloseNotification,
                object: panel,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self,
                          !self.isClosingPanels,
                          self.overlayGeneration == generation else {
                        return
                    }
                    self.finish(with: nil)
                }
            })
        }

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(workspaceCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { _ in
            cancelIfCurrent()
        })
        workspaceObservers.append(workspaceCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { _ in
            cancelIfCurrent()
        })
    }

    private func removeLifecycleObservers() {
        let center = NotificationCenter.default
        appObservers.forEach(center.removeObserver)
        appObservers.removeAll()
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach(workspaceCenter.removeObserver)
        workspaceObservers.removeAll()
    }

    private func updateHighlight(at point: CGPoint) {
        let highlighted = selectableWindows.first(where: { $0.appKitFrame.contains(point) })
        for view in overlayViews {
            view.highlightedWindow = highlighted.map {
                WindowSelectionOverlayView.HighlightedWindow(
                    id: $0.candidate.id,
                    frame: $0.appKitFrame,
                    applicationName: $0.candidate.applicationName,
                    title: $0.candidate.title
                )
            }
        }
    }

    private func selectHighlightedWindow(id: CGWindowID) {
        let selected = selectableWindows.first(where: { $0.candidate.id == id })
        finish(with: selected?.candidate.id)
    }

    private func finish(with windowID: CGWindowID?) {
        overlayGeneration &+= 1
        let completion = completion
        self.completion = nil
        closePanels()
        completion?(windowID)
    }

    private func closePanels() {
        isClosingPanels = true
        defer { isClosingPanels = false }
        removeLifecycleObservers()
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        panels.forEach { $0.close() }
        panels.removeAll()
        overlayViews.removeAll()
        selectableWindows.removeAll()
    }
}

private final class WindowSelectionPanel: NSPanel {
    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }
}
