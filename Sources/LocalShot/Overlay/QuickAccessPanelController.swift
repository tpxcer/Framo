import AppKit
import LocalShotCore
import SwiftUI

struct QuickAccessActions {
    let copy: () -> Bool
    let annotate: () -> Void
    let beautify: () -> Void
    let pin: () -> Void
    let recognizeText: () -> Void
    let translate: () -> Void
    let saveAs: () -> Void
    let reveal: () -> Void
    let delete: () -> Void
    let dismiss: () -> Void
}

@MainActor
final class QuickAccessPanelModel: ObservableObject {
    @Published private(set) var remainingProgress: Double = 1
    @Published private(set) var showsCopiedFeedback = false
    let hasAutoClose: Bool

    private let totalDuration: TimeInterval
    private var remainingTime: TimeInterval
    private var isHovered = false
    private var countdownTimer: Timer?
    private var copiedFeedbackTask: Task<Void, Never>?
    private var onExpire: (() -> Void)?

    init(autoCloseInterval: TimeInterval, onExpire: @escaping () -> Void) {
        let normalized = max(0, autoCloseInterval)
        totalDuration = normalized
        remainingTime = normalized
        hasAutoClose = normalized > 0
        self.onExpire = onExpire
    }

    func startCountdown() {
        stopCountdown()
        guard hasAutoClose else { return }
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    func setHovered(_ hovered: Bool) {
        isHovered = hovered
    }

    func triggerCopyFeedback() {
        copiedFeedbackTask?.cancel()
        showsCopiedFeedback = true
        copiedFeedbackTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: 900_000_000)
            } catch {
                return
            }
            self?.showsCopiedFeedback = false
        }
    }

    func invalidate() {
        stopCountdown()
        copiedFeedbackTask?.cancel()
        copiedFeedbackTask = nil
        onExpire = nil
    }

    private func tick() {
        guard !isHovered else { return }
        remainingTime = max(0, remainingTime - 0.1)
        remainingProgress = totalDuration > 0 ? remainingTime / totalDuration : 0
        if remainingTime <= 0 {
            let expire = onExpire
            invalidate()
            expire?()
        }
    }

    private func stopCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = nil
    }
}

@MainActor
final class QuickAccessPanelController {
    private var panel: NSPanel?
    private var panelModel: QuickAccessPanelModel?

    func show(
        asset: CaptureAsset,
        autoCloseInterval: TimeInterval = 15,
        actions: QuickAccessActions
    ) {
        dismiss()

        let model = QuickAccessPanelModel(autoCloseInterval: autoCloseInterval) { [weak self] in
            self?.dismiss()
        }
        panelModel = model

        let wrappedActions = QuickAccessActions(
            copy: {
                let succeeded = actions.copy()
                if succeeded {
                    model.triggerCopyFeedback()
                }
                return succeeded
            },
            annotate: actions.annotate,
            beautify: actions.beautify,
            pin: actions.pin,
            recognizeText: actions.recognizeText,
            translate: actions.translate,
            saveAs: actions.saveAs,
            reveal: actions.reveal,
            delete: actions.delete,
            dismiss: actions.dismiss
        )

        let rootView = QuickAccessView(asset: asset, actions: wrappedActions, model: model)
        let hostingController = NSHostingController(rootView: rootView)
        let size = NSSize(width: 456, height: 112)
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentViewController = hostingController
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visibleFrame = screen.visibleFrame
            panel.setFrameOrigin(
                NSPoint(
                    x: visibleFrame.maxX - size.width - 20,
                    y: visibleFrame.minY + 20
                )
            )
        }

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !reduceMotion {
            panel.alphaValue = 0
        }
        panel.orderFrontRegardless()
        if !reduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                panel.animator().alphaValue = 1
            }
        }
        self.panel = panel
        model.startCountdown()
    }

    func dismiss() {
        panelModel?.invalidate()
        panelModel = nil
        panel?.close()
        panel = nil
    }
}
