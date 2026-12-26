import LocalShotBeautification
import SwiftUI

struct ImageBeautifierView: View {
    @ObservedObject var model: ImageBeautifierModel

    private let swatchColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("图片美化")
                        .font(.headline)
                    Text("原截图保持不变，可一键复制或导出新图片")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    model.reset()
                } label: {
                    Label("恢复默认", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 10))

                Button {
                    model.exportAs()
                } label: {
                    Label("导出 PNG", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(LocalShotIconButtonStyle(horizontalPadding: 10))

                Button {
                    model.copyToClipboard()
                } label: {
                    Label(
                        model.showsCopiedFeedback ? "已复制" : "复制图片",
                        systemImage: model.showsCopiedFeedback ? "checkmark" : "doc.on.doc"
                    )
                }
                .buttonStyle(LocalShotPrimaryButtonStyle(horizontalPadding: 12))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(LocalShotBackground().ignoresSafeArea(edges: .top))

            Divider()

            HSplitView {
                ImageBeautificationPreview(model: model)
                    .frame(minWidth: 560)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 11) {
                        sidebarCard {
                            VStack(alignment: .leading, spacing: 9) {
                                HStack {
                                    Text("背景")
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    LocalShotTag(text: model.backgroundPreset.displayName)
                                }

                                LazyVGrid(columns: swatchColumns, spacing: 8) {
                                    ForEach(BeautificationBackgroundPreset.allCases) { preset in
                                        BackgroundSwatchButton(
                                            preset: preset,
                                            isSelected: model.backgroundPreset == preset
                                        ) {
                                            model.backgroundPreset = preset
                                        }
                                    }
                                }
                            }
                        }

                        sidebarCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("输出比例")
                                    .font(.subheadline.weight(.semibold))

                                HStack(spacing: 6) {
                                    ForEach(BeautificationAspectRatio.allCases) { ratio in
                                        let isSelected = model.aspectRatio == ratio
                                        Button {
                                            model.aspectRatio = ratio
                                        } label: {
                                            Text(ratio.displayName)
                                                .font(.caption.weight(.medium))
                                                .frame(maxWidth: .infinity)
                                                .frame(height: 26)
                                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                                .background(
                                                    isSelected ? LocalShotTheme.accentButtonFill : LocalShotTheme.tagBackground,
                                                    in: Capsule()
                                                )
                                                .contentShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("输出比例 \(ratio.displayName)")
                                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                                    }
                                }
                            }
                        }

                        sidebarCard {
                            VStack(alignment: .leading, spacing: 11) {
                                sliderControl(
                                    title: "边距",
                                    value: $model.padding,
                                    range: 0...160,
                                    step: 4,
                                    formattedValue: "\(Int(model.padding)) px"
                                )

                                sliderControl(
                                    title: "圆角",
                                    value: $model.cornerRadius,
                                    range: 0...80,
                                    step: 2,
                                    formattedValue: "\(Int(model.cornerRadius)) px"
                                )

                                sliderControl(
                                    title: "阴影大小",
                                    value: $model.shadowRadius,
                                    range: 0...48,
                                    step: 2,
                                    formattedValue: "\(Int(model.shadowRadius)) px"
                                )

                                sliderControl(
                                    title: "阴影强度",
                                    value: $model.shadowOpacity,
                                    range: 0...0.6,
                                    step: 0.05,
                                    formattedValue: "\(Int(model.shadowOpacity * 100))%"
                                )
                            }
                        }

                        if let errorMessage = model.errorMessage {
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .textSelection(.enabled)
                                .padding(.horizontal, 4)
                        }
                    }
                    .padding(14)
                }
                .background(LocalShotBackground())
                .frame(minWidth: 268, idealWidth: 300, maxWidth: 348)
            }
        }
        .frame(minWidth: 850, minHeight: 560)
        .tint(LocalShotTheme.accent)
    }

    private func sidebarCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return content()
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LocalShotTheme.card, in: shape)
            .overlay {
                shape.stroke(LocalShotTheme.cardStroke, lineWidth: 1)
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [LocalShotTheme.glassHighlight, .clear],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: 0.8
                )
            }
    }

    private func sliderControl(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        formattedValue: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                LocalShotTag(text: formattedValue)
            }
            LocalShotSlider(
                value: value,
                range: range,
                step: step,
                label: title,
                formattedValue: formattedValue
            )
        }
    }
}

private struct BackgroundSwatchButton: View {
    let preset: BeautificationBackgroundPreset
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var hoverState = HoverState()

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Button(action: action) {
            ZStack {
                if preset == .transparent {
                    CheckerboardView(squareSize: 6)
                } else {
                    BeautificationBackgroundView(background: preset.background)
                }
            }
            .frame(height: 36)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(LocalShotTheme.cardStroke, lineWidth: 0.9)
            }
            .padding(2)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(LocalShotTheme.accentButtonFill, lineWidth: 2)
                } else if hoverState.isHovered {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(LocalShotTheme.accent.opacity(0.45), lineWidth: 1.5)
                }
            }
            .scaleEffect(hoverState.isHovered && !reduceMotion ? 1.04 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hoverState.isHovered)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoverState.isHovered = hovering
        }
        .help(preset.displayName)
        .accessibilityLabel("背景 \(preset.displayName)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @MainActor
    private final class HoverState: ObservableObject {
        @Published var isHovered = false
    }
}

private struct CheckerboardView: View {
    let squareSize: CGFloat

    var body: some View {
        Canvas { context, size in
            let light = Color.white
            let dark = Color(white: 0.86)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(light))
            let rows = Int(ceil(size.height / squareSize))
            let cols = Int(ceil(size.width / squareSize))
            for row in 0..<rows {
                for col in 0..<cols where (row + col).isMultiple(of: 2) {
                    let rect = CGRect(
                        x: CGFloat(col) * squareSize,
                        y: CGFloat(row) * squareSize,
                        width: squareSize,
                        height: squareSize
                    )
                    context.fill(Path(rect), with: .color(dark))
                }
            }
        }
    }
}

private struct BeautificationBackgroundView: View {
    let background: BeautificationBackground

    var body: some View {
        switch background {
        case let .solid(color):
            swiftUIColor(color)
        case let .linearGradient(start, end):
            LinearGradient(
                colors: [swiftUIColor(start), swiftUIColor(end)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private func swiftUIColor(_ color: BeautificationColor) -> Color {
        Color(
            red: color.red,
            green: color.green,
            blue: color.blue,
            opacity: color.alpha
        )
    }
}

private struct ImageBeautificationPreview: View {
    @ObservedObject var model: ImageBeautifierModel

    var body: some View {
        GeometryReader { proxy in
            let canvasSize = ImageBeautificationRenderer.outputSize(
                imageSize: model.sourcePixelSize,
                options: model.options
            )
            let available = CGSize(
                width: max(1, proxy.size.width - 56),
                height: max(1, proxy.size.height - 56)
            )
            let scale = min(
                available.width / canvasSize.width,
                available.height / canvasSize.height
            )
            let previewCanvas = CGSize(
                width: canvasSize.width * scale,
                height: canvasSize.height * scale
            )
            let previewImage = CGSize(
                width: model.sourcePixelSize.width * scale,
                height: model.sourcePixelSize.height * scale
            )

            ZStack {
                LocalShotTheme.canvasStage

                ZStack {
                    if model.backgroundPreset == .transparent {
                        CheckerboardView(squareSize: 10)
                    } else {
                        BeautificationBackgroundView(background: model.backgroundPreset.background)
                    }

                    Image(nsImage: model.image)
                        .resizable()
                        .frame(width: previewImage.width, height: previewImage.height)
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: model.cornerRadius * scale,
                                style: .continuous
                            )
                        )
                        .shadow(
                            color: .black.opacity(model.shadowOpacity),
                            radius: min(model.shadowRadius, model.padding) * scale,
                            y: max(1, model.shadowRadius * 0.18 * scale)
                        )
                }
                .frame(width: previewCanvas.width, height: previewCanvas.height)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(.black.opacity(0.10), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
            }
        }
    }
}
