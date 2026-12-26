import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageBeautificationRendererError: LocalizedError {
    case imageReadFailed
    case contextCreationFailed
    case imageWriteFailed

    public var errorDescription: String? {
        switch self {
        case .imageReadFailed: "无法读取原始图片。"
        case .contextCreationFailed: "无法创建美化图片。"
        case .imageWriteFailed: "无法写入美化图片。"
        }
    }
}

public enum ImageBeautificationRenderer {
    public static func outputSize(
        imageSize: CGSize,
        options: ImageBeautificationOptions
    ) -> CGSize {
        let padding = max(0, options.padding)
        var width = max(1, imageSize.width + padding * 2)
        var height = max(1, imageSize.height + padding * 2)

        if let ratio = options.aspectRatio.widthToHeight {
            if width / height > ratio {
                height = width / ratio
            } else {
                width = height * ratio
            }
        }

        return CGSize(width: ceil(width), height: ceil(height))
    }

    public static func loadOrientedImage(from url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let pixelWidth = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let pixelHeight = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              pixelWidth > 0,
              pixelHeight > 0 else {
            return nil
        }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        if orientation == 1 {
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(pixelWidth, pixelHeight)
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    public static func renderImage(
        baseImageURL: URL,
        options: ImageBeautificationOptions
    ) throws -> CGImage {
        guard let baseImage = loadOrientedImage(from: baseImageURL) else {
            throw ImageBeautificationRendererError.imageReadFailed
        }

        let imageSize = CGSize(width: baseImage.width, height: baseImage.height)
        let canvasSize = outputSize(imageSize: imageSize, options: options)
        guard let context = CGContext(
            data: nil,
            width: Int(canvasSize.width),
            height: Int(canvasSize.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw ImageBeautificationRendererError.contextCreationFailed
        }

        let canvas = CGRect(origin: .zero, size: canvasSize)
        drawBackground(options.background, in: canvas, context: context)

        let imageRect = CGRect(
            x: (canvas.width - imageSize.width) / 2,
            y: (canvas.height - imageSize.height) / 2,
            width: imageSize.width,
            height: imageSize.height
        )
        let cornerRadius = min(
            max(0, options.cornerRadius),
            min(imageRect.width, imageRect.height) / 2
        )

        // 先将原图裁切到圆角离屏图中，再直接带阴影绘制，确保原图内部透明区域不被黑底填充
        guard let roundedContext = CGContext(
            data: nil,
            width: Int(imageSize.width),
            height: Int(imageSize.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw ImageBeautificationRendererError.contextCreationFailed
        }
        let localRect = CGRect(origin: .zero, size: imageSize)
        let localPath = CGPath(
            roundedRect: localRect,
            cornerWidth: cornerRadius,
            cornerHeight: cornerRadius,
            transform: nil
        )
        roundedContext.addPath(localPath)
        roundedContext.clip()
        roundedContext.interpolationQuality = .high
        roundedContext.draw(baseImage, in: localRect)
        guard let roundedImage = roundedContext.makeImage() else {
            throw ImageBeautificationRendererError.contextCreationFailed
        }

        let shadowRadius = min(max(0, options.shadowRadius), max(0, options.padding))
        context.saveGState()
        if shadowRadius > 0, options.shadowOpacity > 0 {
            context.setShadow(
                offset: CGSize(width: 0, height: -max(1, shadowRadius * 0.18)),
                blur: shadowRadius,
                color: CGColor(gray: 0, alpha: min(max(options.shadowOpacity, 0), 1))
            )
        }
        context.interpolationQuality = .high
        context.draw(roundedImage, in: imageRect)
        context.restoreGState()

        guard let renderedImage = context.makeImage() else {
            throw ImageBeautificationRendererError.imageWriteFailed
        }
        return renderedImage
    }

    public static func render(
        baseImageURL: URL,
        options: ImageBeautificationOptions,
        outputURL: URL
    ) throws {
        let renderedImage = try renderImage(baseImageURL: baseImageURL, options: options)
        guard let destination = CGImageDestinationCreateWithURL(
                outputURL as CFURL,
                UTType.png.identifier as CFString,
                1,
                nil
              ) else {
            throw ImageBeautificationRendererError.imageWriteFailed
        }
        CGImageDestinationAddImage(destination, renderedImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageBeautificationRendererError.imageWriteFailed
        }
    }

    private static func drawBackground(
        _ background: BeautificationBackground,
        in rect: CGRect,
        context: CGContext
    ) {
        switch background {
        case let .solid(color):
            context.setFillColor(cgColor(color))
            context.fill(rect)
        case let .linearGradient(start, end):
            let colors = [cgColor(start), cgColor(end)] as CFArray
            let gradient = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                colors: colors,
                locations: [0, 1]
            )
            guard let gradient else {
                context.setFillColor(cgColor(start))
                context.fill(rect)
                return
            }
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: rect.minX, y: rect.maxY),
                end: CGPoint(x: rect.maxX, y: rect.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
    }

    private static func cgColor(_ color: BeautificationColor) -> CGColor {
        CGColor(
            red: color.red,
            green: color.green,
            blue: color.blue,
            alpha: color.alpha
        )
    }
}
