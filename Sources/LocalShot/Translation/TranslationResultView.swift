import LocalShotTranslation
import SwiftUI
@preconcurrency import Translation

@available(macOS 15.0, *)
struct TranslationResultView: View {
    @ObservedObject var model: TranslationResultModel

    private let languageOptions: [(String, String)] = [
        ("zh-Hans", "简体中文"),
        ("en", "英语"),
        ("ja", "日语"),
        ("ko", "韩语"),
        ("fr", "法语"),
        ("de", "德语"),
        ("es", "西班牙语")
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("原位置翻译")
                        .font(.headline)
                    Text(model.asset.url.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Picker("目标语言", selection: $model.targetLanguageIdentifier) {
                    ForEach(languageOptions, id: \.0) { option in
                        Text(option.1).tag(option.0)
                    }
                }
                .frame(width: 170)

                Toggle("显示译文", isOn: $model.showsTranslation)
                    .toggleStyle(.switch)

                Button {
                    model.copySourceText()
                } label: {
                    Label(
                        model.copiedFeedbackKey == "all-source" ? "已复制" : "复制原文",
                        systemImage: model.copiedFeedbackKey == "all-source" ? "checkmark" : "doc.on.doc"
                    )
                }
                .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 10))
                .disabled(model.combinedSourceText.isEmpty)

                Button {
                    model.copyTargetText()
                } label: {
                    Label(
                        model.copiedFeedbackKey == "all-target" ? "已复制" : "复制译文",
                        systemImage: model.copiedFeedbackKey == "all-target" ? "checkmark" : "doc.on.doc"
                    )
                }
                .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 10))
                .disabled(model.combinedTargetText.isEmpty)

                Button {
                    model.exportAs()
                } label: {
                    Label("导出图片", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(LocalShotPrimaryButtonStyle(horizontalPadding: 12))
                .disabled(model.translatedBlocks.isEmpty)
            }
            .padding(14)
            .background(LocalShotBackground().ignoresSafeArea(edges: .top))

            Divider()

            HSplitView {
                TranslationPreviewView(model: model)
                    .frame(minWidth: 560)

                VStack(alignment: .leading, spacing: 8) {
                    if model.isRecognizing {
                        ProgressView("正在识别文字…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if model.isTranslating {
                        ProgressView("正在使用系统翻译…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let errorMessage = model.errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .padding()
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 10) {
                                ForEach(model.translatedBlocks) { block in
                                    TranslationBlockCard(
                                        block: block,
                                        copiedSource: model.copiedFeedbackKey == "src-\(block.id.uuidString)",
                                        copiedTarget: model.copiedFeedbackKey == "tgt-\(block.id.uuidString)",
                                        onCopySource: { model.copySourceBlock(block) },
                                        onCopyTarget: { model.copyTargetBlock(block) }
                                    )
                                }
                            }
                            .padding(12)
                        }
                    }
                }
                .background(LocalShotTheme.canvasStage)
                .frame(minWidth: 280, idealWidth: 330)
            }
        }
        .frame(minWidth: 920, minHeight: 620)
        .tint(LocalShotTheme.accent)
        .translationTask(model.configuration) { session in
            await translate(using: session)
        }
    }

    nonisolated private func translate(using session: TranslationSession) async {
        let ocrBlocks = await MainActor.run { model.ocrBlocks }
        guard !ocrBlocks.isEmpty else {
            return
        }
        await MainActor.run { model.beginTranslation() }

        if session.sourceLanguage != nil {
            do {
                try await session.prepareTranslation()
            } catch {
                await MainActor.run {
                    model.failTranslation("准备系统语言资源失败：\(error.localizedDescription)")
                }
                return
            }
        }

        do {
            let requests = ocrBlocks.map {
                TranslationSession.Request(
                    sourceText: $0.text,
                    clientIdentifier: $0.id.uuidString
                )
            }
            let responses = try await session.translations(from: requests)
            let ocrByID = Dictionary(uniqueKeysWithValues: ocrBlocks.map { ($0.id.uuidString, $0) })
            let blocks = responses.compactMap { response -> TranslationTextBlock? in
                guard let identifier = response.clientIdentifier,
                      let sourceBlock = ocrByID[identifier] else {
                    return nil
                }
                return TranslationTextBlock(
                    id: sourceBlock.id,
                    sourceText: sourceBlock.text,
                    targetText: response.targetText,
                    boundingBox: sourceBlock.boundingBox
                )
            }
            await MainActor.run { model.completeTranslation(blocks) }
        } catch {
            await MainActor.run {
                model.failTranslation("系统翻译失败：\(error.localizedDescription)")
            }
        }
    }
}

@available(macOS 15.0, *)
private struct TranslationBlockCard: View {
    let block: TranslationTextBlock
    let copiedSource: Bool
    let copiedTarget: Bool
    let onCopySource: () -> Void
    let onCopyTarget: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var hoverState = HoverState()

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 6) {
                Text(block.sourceText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Spacer(minLength: 6)
                Button(action: onCopySource) {
                    Image(systemName: copiedSource ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(copiedSource ? LocalShotTheme.accent : .secondary)
                        .frame(width: 22, height: 20)
                }
                .buttonStyle(.plain)
                .opacity(hoverState.isHovered || copiedSource ? 1 : 0.62)
                .help(copiedSource ? "已复制原文" : "复制此原文块")
                .accessibilityLabel(copiedSource ? "已复制原文" : "复制此原文块")
            }

            Divider()
                .opacity(0.6)

            HStack(alignment: .top, spacing: 6) {
                Text(block.targetText)
                    .textSelection(.enabled)
                Spacer(minLength: 6)
                Button(action: onCopyTarget) {
                    Image(systemName: copiedTarget ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(copiedTarget ? LocalShotTheme.accent : .secondary)
                        .frame(width: 22, height: 20)
                }
                .buttonStyle(.plain)
                .opacity(hoverState.isHovered || copiedTarget ? 1 : 0.62)
                .help(copiedTarget ? "已复制译文" : "复制此译文块")
                .accessibilityLabel(copiedTarget ? "已复制译文" : "复制此译文块")
            }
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
