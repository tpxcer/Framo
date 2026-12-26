import AppKit
import LocalShotCore

struct SelectionSnappingCandidate {
    let candidate: WindowCaptureCandidate
    let frame: CGRect
    let applicationName: String
    let title: String
}

@MainActor
final class SelectionOverlayController {
    struct Result {
        let screen: NSScreen
        let displayID: CGDirectDisplayID
        let sourceRect: CGRect
        let targetWindow: WindowCaptureCandidate?

        init(
            screen: NSScreen,
            displayID: CGDirectDisplayID,
            sourceRect: CGRect,
            targetWindow: WindowCaptureCandidate? = nil
        ) {
            self.screen = screen
            self.displayID = displayID
            self.sourceRect = sourceRect
            self.targetWindow = targetWindow
        }
    }

    private var panels: [NSPanel] = []
    private var keyMonitor: Any?
    private var appObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isClosingPanels = false
    private var overlayGeneration: UInt64 = 0
    private var completion: ((Result?) -> Void)?

    var hasActiveOverlay: Bool {
        !panels.isEmpty
    }

    var hasVisiblePanel: Bool {
        panels.contains { $0.isVisible }
    }

    func begin(
        previewImages: [CGDirectDisplayID: CGImage] = [:],
        candidates: [WindowCaptureCandidate] = [],
        initialSelections: [CGDirectDisplayID: CGRect] = [:],
        initialCursorPoints: [CGDirectDisplayID: CGPoint] = [:],
        showsPreviewAsBackground: Bool = false,
        locksSnappedWindows: Bool = true,
        instructionText: String = "拖动选择截图区域  ·  右键或 Esc 取消",
        completion: @escaping (Result?) -> Void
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

        for screen in NSScreen.screens {
            guard let displayID = screen.localShotDisplayID else {
                continue
            }
            let panel = SelectionPanel(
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
            panel.ignoresMouseEvents = false

            let snappingCandidates: [SelectionSnappingCandidate] = candidates.compactMap {
                candidate -> SelectionSnappingCandidate? in
                let globalFrame = ScreenCoordinateConverter.appKitWindowRect(
                    fromScreenCaptureKitFrame: candidate.frame,
                    primaryScreenHeight: primaryScreenHeight
                )
                let intersection = globalFrame.intersection(screen.frame)
                guard intersection.width >= 24, intersection.height >= 24 else {
                    return nil
                }
                return SelectionSnappingCandidate(
                    candidate: candidate,
                    frame: intersection.offsetBy(
                        dx: -screen.frame.minX,
                        dy: -screen.frame.minY
                    ),
                    applicationName: candidate.applicationName,
                    title: candidate.title
                )
            }

            let view = SelectionOverlayView(
                frame: CGRect(origin: .zero, size: screen.frame.size),
                frozenImage: previewImages[displayID],
                scaleFactor: screen.backingScaleFactor,
                snappingCandidates: snappingCandidates,
                initialSelectionRect: initialSelections[displayID] ?? .zero,
                initialCursorPoint: initialCursorPoints[displayID],
                showsFrozenImageAsBackground: showsPreviewAsBackground,
                instructionText: instructionText
            )
            view.onSelection = { [weak self, weak screen] rect, targetWindow in
                guard let self else {
                    return
                }
                guard let screen else {
                    self.finish(with: nil)
                    return
                }
                let sourceRect = ScreenCoordinateConverter.screenCaptureKitSourceRect(
                    fromAppKitSelection: rect,
                    screenHeight: screen.frame.height
                )
                self.finish(with: Result(
                    screen: screen,
                    displayID: displayID,
                    sourceRect: sourceRect,
                    targetWindow: locksSnappedWindows ? targetWindow : nil
                ))
            }
            view.onCancel = { [weak self] in
                self?.finish(with: nil)
            }
            panel.contentView = view
            panels.append(panel)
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

    private func finish(with result: Result?) {
        overlayGeneration &+= 1
        let completion = completion
        self.completion = nil
        closePanels()
        completion?(result)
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
    }
}

private final class SelectionPanel: NSPanel {
    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }
}
