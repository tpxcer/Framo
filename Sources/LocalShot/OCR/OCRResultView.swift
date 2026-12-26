import LocalShotVision
import SwiftUI

struct OCRResultView: View {
    @ObservedObject var model: OCRResultModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("文字识别")
                        .font(.headline)
                    Text(model.asset.url.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    model.recognize()
                } label: {
                    Label("重新识别", systemImage: "arrow.clockwise")
                }
                .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 10))
                .disabled(model.isLoading)

                Button {
                    model.copyAll()
                } label: {
                    Label(
                        model.copiedAll ? "已复制" : "复制全部",
                        systemImage: model.copiedAll ? "checkmark" : "doc.on.doc"
                    )
                }
                .buttonStyle(LocalShotPrimaryButtonStyle(horizontalPadding: 12))
                .disabled(model.combinedText.isEmpty)
            }
            .padding(16)
            .background(LocalShotBackground().ignoresSafeArea(edges: .top))

            Divider()

            Group {
                if model.isLoading {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("正在本地识别文字…")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage = model.errorMessage {
                    VStack(spacing: 10) {
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("没有识别到文字")
                            .font(.headline)
                        Text(errorMessage)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(model.blocks) { block in
                                OCRBlockCard(
                                    block: block,
                                    isCopied: model.copiedBlockID == block.id,
                                    onCopy: { model.copyBlock(block) }
                                )
                            }
                        }
                        .padding(16)
                    }
                }
            }
        }
        .frame(minWidth: 520, minHeight: 420)
        .background(LocalShotTheme.canvasStage)
        .tint(LocalShotTheme.accent)
    }
}

private struct OCRBlockCard: View {
    let block: OCRTextBlock
    let isCopied: Bool
    let onCopy: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var hoverState = HoverState()

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Text(block.text)
                    .textSelection(.enabled)
                Spacer(minLength: 8)
                Button(action: onCopy) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(isCopied ? LocalShotTheme.accent : .secondary)
                        .frame(width: 24, height: 22)
                }
                .buttonStyle(.plain)
                .opacity(hoverState.isHovered || isCopied ? 1 : 0.62)
                .help(isCopied ? "已复制" : "复制此文字块")
                .accessibilityLabel(isCopied ? "已复制" : "复制此文字块")
            }
            LocalShotTag(text: "置信度 \(Int(block.confidence * 100))%")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(LocalShotTheme.card, in: shape)
        .overlay {
            shape.stroke(
                hoverState.isHovered ? LocalShotTheme.accent.opacity(0.38) : LocalShotTheme.cardStroke,
                lineWidth: 1
            )
        }
        .shadow(color: .black.opacity(hoverState.isHovered ? 0.06 : 0.025), radius: hoverState.isHovered ? 6 : 2, y: 1)
        .onHover { hovering in
            hoverState.isHovered = hovering
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hoverState.isHovered)
    }

    @MainActor
    private final class HoverState: ObservableObject {
        @Published var isHovered = false
    }
}
