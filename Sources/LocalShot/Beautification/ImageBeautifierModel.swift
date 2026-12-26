import AppKit
import ImageIO
import LocalShotBeautification
import LocalShotCore
import UniformTypeIdentifiers

enum ImageBeautifierModelError: LocalizedError {
    case imageReadFailed

    var errorDescription: String? {
        "无法读取需要美化的截图。"
    }
}

@MainActor
final class ImageBeautifierModel: ObservableObject {
    @Published var backgroundPreset: BeautificationBackgroundPreset = .system
    @Published var padding = 56.0
    @Published var cornerRadius = 18.0
    @Published var shadowRadius = 20.0
    @Published var shadowOpacity = 0.28
    @Published var aspectRatio: BeautificationAspectRatio = .automatic
    @Published var errorMessage: String?
    @Published private(set) var showsCopiedFeedback = false

    let asset: CaptureAsset
    let image: NSImage
    let sourcePixelSize: CGSize
    private var copiedFeedbackTask: Task<Void, Never>?

    init(asset: CaptureAsset) throws {
        guard let cgImage = ImageBeautificationRenderer.loadOrientedImage(from: asset.url) else {
            throw ImageBeautifierModelError.imageReadFailed
        }
        self.asset = asset
        sourcePixelSize = CGSize(width: cgImage.width, height: cgImage.height)
        self.image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    deinit {
        copiedFeedbackTask?.cancel()
    }

    var options: ImageBeautificationOptions {
        ImageBeautificationOptions(
            background: backgroundPreset.background,
            padding: padding,
            cornerRadius: cornerRadius,
            shadowRadius: shadowRadius,
            shadowOpacity: shadowOpacity,
            aspectRatio: aspectRatio
        )
    }

    func reset() {
        backgroundPreset = .system
        padding = 56
        cornerRadius = 18
        shadowRadius = 20
        shadowOpacity = 0.28
        aspectRatio = .automatic
        errorMessage = nil
        clearCopiedFeedback()
    }

    func copyToClipboard() {
        do {
            let renderedCGImage = try ImageBeautificationRenderer.renderImage(
                baseImageURL: asset.url,
                options: options
            )
            let renderedImage = NSImage(
                cgImage: renderedCGImage,
                size: NSSize(width: renderedCGImage.width, height: renderedCGImage.height)
            )
            let item = NSPasteboardItem()
            if let pngData = Self.pngData(from: renderedCGImage) {
                item.setData(pngData, forType: .png)
            }
            if let tiffData = renderedImage.tiffRepresentation {
                item.setData(tiffData, forType: .tiff)
            }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            guard !item.types.isEmpty, pasteboard.writeObjects([item]) else {
                clearCopiedFeedback()
                errorMessage = "复制到剪贴板失败。"
                return
            }
            errorMessage = nil
            triggerCopiedFeedback()
        } catch {
            clearCopiedFeedback()
            errorMessage = "复制美化图片失败：\(error.localizedDescription)"
        }
    }

    private static func pngData(from image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return data as Data
    }

    private func clearCopiedFeedback() {
        copiedFeedbackTask?.cancel()
        copiedFeedbackTask = nil
        showsCopiedFeedback = false
    }

    private func triggerCopiedFeedback() {
        copiedFeedbackTask?.cancel()
        showsCopiedFeedback = true
        copiedFeedbackTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: 1_000_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.showsCopiedFeedback = false
        }
    }

    func exportAs() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = asset.url
            .deletingPathExtension()
            .lastPathComponent + "-styled.png"
        panel.canCreateDirectories = true

        panel.begin { [weak self] response in
            guard let self, response == .OK, let outputURL = panel.url else {
                return
            }
            do {
                try LocalFileExporter.exportGeneratedFile(to: outputURL) { temporaryURL in
                    try ImageBeautificationRenderer.render(
                        baseImageURL: self.asset.url,
                        options: self.options,
                        outputURL: temporaryURL
                    )
                }
                self.errorMessage = nil
            } catch {
                self.errorMessage = "导出美化图片失败：\(error.localizedDescription)"
            }
        }
    }
}
