import AppKit
import SwiftUI

@MainActor
final class ScrollingCaptureProgressController {
    private var panel: NSPanel?
    private var localKeyMonitor: Any?
    private var globalKeyMonitor: Any?

    func show(
        onFinish: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) -> ScrollingCaptureProgressModel {
        dismiss()
        let model = ScrollingCaptureProgressModel(
            onFinish: onFinish,
            onCancel: onCancel
        )
        let hostingController = NSHostingController(
            rootView: ScrollingCaptureProgressView(model: model)
        )
        let size = NSSize(width: 300, height: 560)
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

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            panel.setFrameOrigin(NSPoint(
                x: screen.visibleFrame.maxX - size.width - 24,
                y: screen.visibleFrame.midY - size.height / 2
            ))
        }
        panel.orderFrontRegardless()
        self.panel = panel

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                onCancel()
                return nil
            }
            return event
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                Task { @MainActor in
                    onCancel()
                }
            }
        }
        return model
    }

    func dismiss() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        panel?.close()
        panel = nil
    }
}

@MainActor
final class ScrollingCaptureProgressModel: ObservableObject {
    @Published var pageCount = 1
    @Published var status = "请用鼠标或触控板慢慢向下滚动"
    @Published var previewImage: NSImage?
    let onFinish: () -> Void
    let onCancel: () -> Void

    init(
        onFinish: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onFinish = onFinish
        self.onCancel = onCancel
    }
}

private struct ScrollingCaptureProgressView: View {
    @ObservedObject var model: ScrollingCaptureProgressModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var pulseState = PulseState()

    var body: some View {
        let panelShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(LocalShotTheme.accent)
                    .frame(width: 8, height: 8)
                    .opacity(pulseState.dimmed ? 0.35 : 1)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 1.0).repeatForever(autoreverses: true),
                        value: pulseState.dimmed
                    )
                Text("区域长截图")
                    .font(.headline)
                Spacer(minLength: 0)
                LocalShotTag(text: "已采集 \(model.pageCount) 段")
            }

            preview

            Text(model.status)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button {
                    model.onFinish()
                } label: {
                    Label("完成", systemImage: "checkmark")
                }
                .buttonStyle(LocalShotPrimaryButtonStyle(horizontalPadding: 12))

                Button {
                    model.onCancel()
                } label: {
                    Label("取消", systemImage: "xmark")
                }
                .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 10))
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(14)
        .frame(width: 300, height: 560)
        .background(.regularMaterial, in: panelShape)
        .overlay {
            panelShape.stroke(.quaternary, lineWidth: 1)
        }
        .overlay {
            panelShape.strokeBorder(
                LinearGradient(
                    colors: [LocalShotTheme.glassHighlight, .clear],
                    startPoint: .top,
                    endPoint: .center
                ),
                lineWidth: 0.9
            )
        }
        .onAppear {
            guard !reduceMotion else { return }
            DispatchQueue.main.async {
                pulseState.dimmed = true
            }
        }
    }

    @MainActor
    private final class PulseState: ObservableObject {
        @Published var dimmed = false
    }

    private var preview: some View {
        ZStack {
            if let previewImage = model.previewImage {
                Image(nsImage: previewImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(6)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "rectangle.stack")
                        .font(.system(size: 26))
                    Text("正在准备实时拼接预览…")
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background(Color.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(.quaternary, lineWidth: 1)
        }
    }
}
