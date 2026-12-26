import AppKit
import LocalShotCore
import SwiftUI

private enum CaptureHistoryModeFilter: String, CaseIterable, Identifiable {
    case all
    case area
    case window
    case fullScreen
    case scrolling

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: "全部"
        case .area: "区域"
        case .window: "窗口"
        case .fullScreen: "全屏"
        case .scrolling: "滚动"
        }
    }

    func matches(_ mode: CaptureMode) -> Bool {
        switch self {
        case .all: true
        case .area: mode == .area
        case .window: mode == .window
        case .fullScreen: mode == .fullScreen
        case .scrolling: mode == .scrolling
        }
    }
}

@MainActor
final class CaptureHistoryFilterModel: ObservableObject {
    @Published var searchText = ""
    @Published fileprivate var mode: CaptureHistoryModeFilter = .all
}

struct CaptureHistoryView: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var filterModel: CaptureHistoryFilterModel
    @ObservedObject var searchModel: CaptureHistorySearchModel

    private let columns = [
        GridItem(.adaptive(minimum: 180, maximum: 240), spacing: 16)
    ]

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Text("截图历史")
                        .font(.title2.weight(.bold))

                    Spacer()

                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("搜索文件名、日期或图片文字", text: $filterModel.searchText)
                            .textFieldStyle(.plain)
                        if !filterModel.searchText.isEmpty {
                            Button {
                                filterModel.searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("清除搜索")
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(width: 286, height: 30)
                    .background(LocalShotTheme.card, in: Capsule())
                    .overlay {
                        Capsule().stroke(LocalShotTheme.cardStroke, lineWidth: 1)
                    }

                    Button {
                        appModel.refreshHistory()
                        searchModel.synchronize(assets: appModel.recentAssets)
                    } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 10))
                }

                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        ForEach(CaptureHistoryModeFilter.allCases) { mode in
                            let isSelected = filterModel.mode == mode
                            Button {
                                filterModel.mode = mode
                            } label: {
                                Text(mode.displayName)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 10)
                                    .frame(height: 24)
                                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                                    .background(
                                        isSelected ? LocalShotTheme.accentButtonFill : LocalShotTheme.tagBackground,
                                        in: Capsule()
                                    )
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("筛选 \(mode.displayName)")
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }

                    Spacer()

                    HStack(spacing: 7) {
                        if searchModel.isIndexing {
                            ProgressView()
                                .controlSize(.small)
                            Text(searchModel.statusMessage)
                                .foregroundStyle(.secondary)
                            Button("停止索引") {
                                searchModel.cancelIndexing()
                            }
                            .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 8))
                        } else {
                            Image(systemName: "text.viewfinder")
                                .foregroundStyle(.secondary)
                            Text(searchModel.errorMessage ?? searchModel.statusMessage)
                                .foregroundColor(
                                    searchModel.errorMessage == nil ? Color.secondary : Color.red
                                )
                            Button("更新文字索引") {
                                searchModel.synchronize(assets: appModel.recentAssets)
                            }
                            .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 8))
                        }
                    }
                    .font(.caption)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 12)

            Divider()

            if filteredAssets.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 34))
                        .foregroundStyle(.secondary)
                    Text(filterModel.searchText.isEmpty ? "暂无截图" : "没有匹配的截图")
                        .font(.headline)
                    Text("截图完成后会自动出现在这里。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                        ForEach(filteredAssets) { asset in
                            HistoryCardView(
                                asset: asset,
                                onOpen: { appModel.showQuickAccess(for: asset) },
                                onCopy: { appModel.copyAssetToClipboard(asset) },
                                onAnnotate: { appModel.openAssetInAnnotationEditor(asset) }
                            )
                        }
                    }
                    .padding(18)
                }
            }
        }
        .frame(minWidth: 700, minHeight: 480)
        .background(LocalShotBackground().ignoresSafeArea())
        .tint(LocalShotTheme.accent)
    }

    private var filteredAssets: [CaptureAsset] {
        let query = filterModel.searchText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedLowercase

        return appModel.recentAssets.filter { asset in
            guard filterModel.mode.matches(asset.mode) else {
                return false
            }
            guard !query.isEmpty else {
                return true
            }
            let filename = asset.url.lastPathComponent.localizedLowercase
            let dateText = asset.createdAt.formatted(
                date: .numeric,
                time: .standard
            ).localizedLowercase
            let recognizedText = searchModel.recognizedText(for: asset).localizedLowercase
            return filename.contains(query)
                || dateText.contains(query)
                || recognizedText.contains(query)
        }
    }
}

private struct HistoryCardView: View {
    let asset: CaptureAsset
    let onOpen: () -> Void
    let onCopy: () -> Bool
    let onAnnotate: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var cardState = CardState()

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let actionsVisible = cardState.isHovered || cardState.showsCopied
        ZStack(alignment: .topTrailing) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 9) {
                    Color.clear
                        .frame(height: 112)
                        .frame(maxWidth: .infinity)
                        .overlay {
                            Image(nsImage: CaptureThumbnail.image(for: asset.url, maxPixelSize: 600))
                                .resizable()
                                .scaledToFill()
                        }
                        .clipped()
                        .background(.quaternary)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                    HStack(spacing: 6) {
                        Image(systemName: asset.mode.symbolName)
                            .foregroundStyle(cardState.isHovered ? LocalShotTheme.accent : .secondary)
                        Text(asset.mode.displayName)
                            .font(.subheadline.weight(.medium))
                        Spacer(minLength: 4)
                        LocalShotTag(text: asset.url.pathExtension.uppercased())
                    }

                    Text(asset.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .contentShape(cardShape)
            }
            .buttonStyle(.plain)
            .help("打开快速操作 · \(asset.url.lastPathComponent)")
            .accessibilityLabel("\(asset.mode.displayName)，\(asset.createdAt.formatted())")

            // 快捷操作作为兄弟层放在外层 ZStack，避免与主按钮手势冲突并保持键盘/VoiceOver 可达
            HStack(spacing: 5) {
                Button {
                    if onCopy() {
                        cardState.triggerCopied()
                    } else {
                        cardState.clearCopied()
                    }
                } label: {
                    Image(systemName: cardState.showsCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 22)
                }
                .buttonStyle(LocalShotPrimaryButtonStyle(horizontalPadding: 0, minHeight: 22, cornerRadius: 6))
                .help(cardState.showsCopied ? "已复制" : "复制截图")
                .accessibilityLabel(cardState.showsCopied ? "已复制" : "复制截图")

                Button {
                    onAnnotate()
                } label: {
                    Image(systemName: "pencil.and.outline")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 22)
                }
                .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 0))
                .help("标注截图")
                .accessibilityLabel("标注截图")
            }
            .padding(16)
            .opacity(actionsVisible ? 1 : 0.001)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: actionsVisible)
        }
        .background(LocalShotTheme.card, in: cardShape)
        .overlay {
            cardShape
                .stroke(
                    cardState.isHovered ? LocalShotTheme.accent.opacity(0.55) : LocalShotTheme.cardStroke,
                    lineWidth: cardState.isHovered ? 1.5 : 1
                )
        }
        .overlay {
            cardShape
                .strokeBorder(
                    LinearGradient(
                        colors: [LocalShotTheme.glassHighlight, .clear],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: 0.8
                )
        }
        .shadow(
            color: Color.black.opacity(cardState.isHovered ? 0.10 : 0.03),
            radius: cardState.isHovered ? 8 : 3,
            y: cardState.isHovered ? 3 : 1
        )
        .onHover { hovering in
            cardState.isHovered = hovering
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: cardState.isHovered)
    }

    @MainActor
    private final class CardState: ObservableObject {
        @Published var isHovered = false
        @Published var showsCopied = false
        private var resetTask: Task<Void, Never>?

        func clearCopied() {
            resetTask?.cancel()
            resetTask = nil
            showsCopied = false
        }

        func triggerCopied() {
            resetTask?.cancel()
            showsCopied = true
            resetTask = Task { @MainActor [weak self] in
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                self?.showsCopied = false
            }
        }

        deinit {
            resetTask?.cancel()
        }
    }
}
