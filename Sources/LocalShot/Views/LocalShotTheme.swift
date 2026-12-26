import AppKit
import SwiftUI

enum LocalShotTheme {
    static let accent = dynamicColor(light: 0x8A5CF6, dark: 0xA78BFA)
    static let accentButtonFill = dynamicColor(light: 0x7544EB, dark: 0x6D3FE0)
    static let base = dynamicColor(light: 0xFCFBFF, dark: 0x191823)
    static let glowRose = dynamicColor(light: 0xF8DCE0, dark: 0x3D2034)
    static let glowViolet = dynamicColor(light: 0xE3DAFD, dark: 0x2C2456)
    static let card = dynamicColor(light: 0xFFFFFF, dark: 0x252433)
    static let cardStroke = dynamicColor(light: 0xECE9F4, dark: 0x42405C)
    static let canvasStage = dynamicColor(light: 0xF3F2F8, dark: 0x14131D)
    static let tagBackground = dynamicColor(light: 0xF0EEF5, dark: 0x34324A)
    static let tagForeground = dynamicColor(light: 0x5C5C66, dark: 0xCAC8DC)
    static let hoverFill = Color(nsColor: dynamicNSColor(light: 0x8A5CF6, dark: 0xA78BFA, lightAlpha: 0.10, darkAlpha: 0.16))
    static let glassHighlight = Color(nsColor: dynamicNSColor(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.72, darkAlpha: 0.12))

    static var accentNSColor: NSColor {
        dynamicNSColor(light: 0x8A5CF6, dark: 0xA78BFA)
    }

    static var overlayPanelNSColor: NSColor {
        dynamicNSColor(light: 0xFFFFFF, dark: 0x22212E, lightAlpha: 0.8, darkAlpha: 0.84)
    }

    static var overlayStrokeNSColor: NSColor {
        dynamicNSColor(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.14)
    }

    static var overlayInkNSColor: NSColor {
        dynamicNSColor(light: 0x2A2833, dark: 0xF2F0FA)
    }

    static var overlayLabelNSColor: NSColor {
        srgb(0x2A2638, alpha: 0.92)
    }

    static func resolved(_ color: NSColor, for appearance: NSAppearance) -> NSColor {
        var resolved = color
        appearance.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB) ?? color
        }
        return resolved
    }

    private static func dynamicColor(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: dynamicNSColor(light: light, dark: dark))
    }

    private static func dynamicNSColor(
        light: UInt32,
        dark: UInt32,
        lightAlpha: CGFloat = 1,
        darkAlpha: CGFloat = 1
    ) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? srgb(dark, alpha: darkAlpha)
                : srgb(light, alpha: lightAlpha)
        }
    }

    private static func srgb(_ hex: UInt32, alpha: CGFloat) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

struct LocalShotBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var motion = GlowMotion()

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let diameter = max(size.width, size.height) * 0.9
            ZStack {
                LocalShotTheme.base
                glow(LocalShotTheme.glowRose, diameter: diameter)
                    .offset(
                        x: size.width * (motion.drifts ? -0.16 : -0.26),
                        y: size.height * (motion.drifts ? -0.14 : -0.26)
                    )
                glow(LocalShotTheme.glowViolet, diameter: diameter)
                    .offset(
                        x: size.width * (motion.drifts ? 0.24 : 0.36),
                        y: size.height * (motion.drifts ? 0.22 : 0.34)
                    )
            }
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 9).repeatForever(autoreverses: true),
                value: motion.drifts
            )
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .onAppear {
            guard !reduceMotion else {
                return
            }
            DispatchQueue.main.async {
                motion.drifts = true
            }
        }
    }

    @MainActor
    private final class GlowMotion: ObservableObject {
        @Published var drifts = false
    }

    private func glow(_ color: Color, diameter: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [color, color.opacity(0)],
                    center: .center,
                    startRadius: 0,
                    endRadius: diameter / 2
                )
            )
            .frame(width: diameter, height: diameter)
    }
}

struct LocalShotTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(LocalShotTheme.tagForeground)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(LocalShotTheme.tagBackground, in: Capsule())
    }
}

struct LocalShotIconButtonStyle: ButtonStyle {
    var isSelected = false
    var isGrouped = false
    var horizontalPadding: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        IconButton(
            configuration: configuration,
            isSelected: isSelected,
            isGrouped: isGrouped,
            horizontalPadding: horizontalPadding
        )
    }

    private struct IconButton: View {
        let configuration: ButtonStyleConfiguration
        let isSelected: Bool
        let isGrouped: Bool
        let horizontalPadding: CGFloat
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @StateObject private var hoverState = HoverState()

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
            configuration.label
                .padding(.horizontal, horizontalPadding)
                .frame(minWidth: 28, minHeight: 26)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(shape.fill(fill))
                .overlay(shape.stroke(stroke, lineWidth: 1))
                .contentShape(shape)
                .scaleEffect(isEnabled && configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.35)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hoverState.isHovered)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
                .onHover { hovering in
                    hoverState.isHovered = hovering
                }
        }

        private var fill: Color {
            if isSelected {
                return LocalShotTheme.accent
            }
            if isEnabled && hoverState.isHovered {
                return LocalShotTheme.hoverFill
            }
            return isGrouped ? .clear : LocalShotTheme.card
        }

        private var stroke: Color {
            if isSelected {
                return .clear
            }
            if isGrouped {
                return .clear
            }
            return isEnabled && hoverState.isHovered
                ? LocalShotTheme.accent.opacity(0.28)
                : LocalShotTheme.cardStroke
        }
    }

    @MainActor
    private final class HoverState: ObservableObject {
        @Published var isHovered = false
    }
}

struct LocalShotPrimaryButtonStyle: ButtonStyle {
    var tint: Color = LocalShotTheme.accentButtonFill
    var horizontalPadding: CGFloat = 12
    var minHeight: CGFloat = 26
    var cornerRadius: CGFloat = 7

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButton(
            configuration: configuration,
            tint: tint,
            horizontalPadding: horizontalPadding,
            minHeight: minHeight,
            cornerRadius: cornerRadius
        )
    }

    private struct PrimaryButton: View {
        let configuration: ButtonStyleConfiguration
        let tint: Color
        let horizontalPadding: CGFloat
        let minHeight: CGFloat
        let cornerRadius: CGFloat
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @StateObject private var hoverState = HoverState()

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            configuration.label
                .font(.system(size: 12.5, weight: .semibold))
                .padding(.horizontal, horizontalPadding)
                .frame(minHeight: minHeight)
                .foregroundStyle(Color.white)
                .background {
                    shape.fill(tint)
                        .overlay {
                            if isEnabled && hoverState.isHovered {
                                shape.fill(Color.black.opacity(0.10))
                            }
                        }
                }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.32), Color.white.opacity(0.06)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                }
                .shadow(color: tint.opacity(isEnabled ? 0.24 : 0), radius: 4, y: 1.5)
                .contentShape(shape)
                .scaleEffect(isEnabled && configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hoverState.isHovered)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
                .onHover { hovering in
                    hoverState.isHovered = hovering
                }
        }
    }

    @MainActor
    private final class HoverState: ObservableObject {
        @Published var isHovered = false
    }
}

struct LocalShotSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let label: String
    var formattedValue: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var interaction = InteractionState()

    var body: some View {
        let span = max(0.000_001, range.upperBound - range.lowerBound)
        let clampedValue = min(max(value, range.lowerBound), range.upperBound)
        let progress = (clampedValue - range.lowerBound) / span
        let thumbDiameter: CGFloat = interaction.isDragging || interaction.isHovered ? 16 : 14

        GeometryReader { proxy in
            let usableWidth = max(1, proxy.size.width - 16)
            let centerX = 8 + usableWidth * progress

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LocalShotTheme.tagBackground)
                    .frame(height: 5)

                Capsule()
                    .fill(LocalShotTheme.accentButtonFill)
                    .frame(width: max(5, usableWidth * progress + 2.5), height: 5)

                Circle()
                    .fill(Color.white)
                    .frame(width: thumbDiameter, height: thumbDiameter)
                    .overlay {
                        Circle()
                            .strokeBorder(LocalShotTheme.accentButtonFill, lineWidth: 2)
                    }
                    .shadow(
                        color: Color.black.opacity(interaction.isDragging ? 0.24 : 0.14),
                        radius: interaction.isDragging ? 4 : 2.5,
                        y: 1
                    )
                    .position(x: centerX, y: proxy.size.height / 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !interaction.isDragging {
                            interaction.isDragging = true
                            // 按在圆钮上时记录相对偏移，避免轻点圆钮边缘就跳步改值
                            if abs(gesture.startLocation.x - centerX) <= 10 {
                                interaction.dragOffsetX = gesture.startLocation.x - centerX
                            } else {
                                interaction.dragOffsetX = 0
                            }
                        }
                        let effectiveX = gesture.location.x - interaction.dragOffsetX
                        let ratio = min(max((effectiveX - 8) / usableWidth, 0), 1)
                        let raw = range.lowerBound + ratio * span
                        value = snapped(raw)
                    }
                    .onEnded { _ in
                        interaction.isDragging = false
                        interaction.dragOffsetX = 0
                    }
            )
            .onHover { hovering in
                interaction.isHovered = hovering
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: interaction.isHovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: interaction.isDragging)
        }
        .frame(height: 22)
        .modifier(SliderKeyboardSupport(
            onDecrement: { value = snapped(value - (step > 0 ? step : span / 20)) },
            onIncrement: { value = snapped(value + (step > 0 ? step : span / 20)) }
        ))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(formattedValue ?? "\(value)")
        .accessibilityAdjustableAction { direction in
            let delta = step > 0 ? step : span / 20
            switch direction {
            case .increment:
                value = snapped(value + delta)
            case .decrement:
                value = snapped(value - delta)
            @unknown default:
                break
            }
        }
    }

    private func snapped(_ raw: Double) -> Double {
        let clamped = min(max(raw, range.lowerBound), range.upperBound)
        guard step > 0 else {
            return clamped
        }
        let steps = ((clamped - range.lowerBound) / step).rounded()
        let result = range.lowerBound + steps * step
        return min(max(result, range.lowerBound), range.upperBound)
    }

    @MainActor
    private final class InteractionState: ObservableObject {
        @Published var isHovered = false
        @Published var isDragging = false
        var dragOffsetX: CGFloat = 0
    }
}

private struct SliderKeyboardSupport: ViewModifier {
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content
                .focusable()
                .onKeyPress(.leftArrow) {
                    onDecrement()
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    onDecrement()
                    return .handled
                }
                .onKeyPress(.rightArrow) {
                    onIncrement()
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    onIncrement()
                    return .handled
                }
        } else {
            content
        }
    }
}
