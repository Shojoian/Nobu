import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A drawing surface for a source, with its origin at the top left as on the web.
nonisolated final class AidokuCanvas {
    let context: CGContext
    let height: CGFloat

    init?(width: CGFloat, height: CGFloat) {
        guard width.isFinite, height.isFinite, width >= 1, height >= 1, width * height <= 100_000_000,
              let context = CGContext(
                  data: nil, width: Int(width.rounded()), height: Int(height.rounded()), bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        self.context = context
        self.height = height.rounded()
        context.interpolationQuality = .high
        // Top-left origin, y going down. The state saved here is what each new transform starts from.
        context.translateBy(x: 0, y: self.height)
        context.scaleBy(x: 1, y: -1)
        context.saveGState()
    }

    /// Replaces the transform: scale, then rotate, then translate, as aidoku-rs works its matrix out.
    func setTransform(translateX: CGFloat, translateY: CGFloat, scaleX: CGFloat, scaleY: CGFloat, angle: CGFloat) {
        context.restoreGState()
        context.saveGState()
        context.scaleBy(x: scaleX, y: scaleY)
        context.rotate(by: angle)
        context.translateBy(x: translateX, y: translateY)
    }

    /// Draws `image`, or the part of it in `source` (in the image's pixels), into `destination`.
    func draw(_ image: CGImage, from source: CGRect? = nil, in destination: CGRect) -> Bool {
        var drawn = image
        if let source {
            let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            let part = source.integral.intersection(bounds)
            guard !part.isNull, part.width >= 1, part.height >= 1, let cropped = image.cropping(to: part) else { return false }
            drawn = cropped
        }
        guard destination.width.isFinite, destination.height.isFinite else { return false }
        context.saveGState()
        // Images draw with their own origin at the bottom: flip them back inside their rectangle.
        context.translateBy(x: destination.minX, y: destination.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(drawn, in: CGRect(origin: .zero, size: destination.size))
        context.restoreGState()
        return true
    }

    func fill(_ rect: CGRect, red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        context.setFillColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
        context.fill(rect)
    }

    func image() -> CGImage? { context.makeImage() }

    nonisolated static func image(from data: [UInt8]) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(Data(data) as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    nonisolated static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

/// aidoku-rs's `canvas` imports, which sources use to put pages that a site cuts up back together.
/// Error codes are aidoku-rs's `CanvasError`: -1 not a canvas, -2 not an image, -3 not image data,
/// -4 a source rectangle outside the image, -7 a path. Paths and text aren't drawn here: sources
/// use them for decoration, and those calls do nothing.
extension AidokuHost {
    nonisolated func canvas(_ name: String, _ int: (Int) -> Int32, _ args: [Double]) -> Answer {
        func float(_ index: Int) -> CGFloat {
            guard index < args.count, args[index].isFinite else { return 0 }
            return CGFloat(args[index])
        }
        func rect(_ start: Int) -> CGRect { CGRect(x: float(start), y: float(start + 1), width: float(start + 2), height: float(start + 3)) }
        func image(_ id: Int32) -> CGImage? {
            if case let .image(image)? = item(id) { return image }
            return nil
        }
        func canvas(_ id: Int32) -> AidokuCanvas? {
            if case let .canvas(canvas)? = item(id) { return canvas }
            return nil
        }
        switch name {
        case "new_context":
            guard let made = AidokuCanvas(width: float(0), height: float(1)) else { return .int(-1) }
            return .int(Int64(store(.canvas(made))))
        case "set_transform":
            guard let target = canvas(int(0)) else { return .int(-1) }
            target.setTransform(translateX: float(1), translateY: float(2), scaleX: float(3), scaleY: float(4), angle: float(5))
            return .int(0)
        case "copy_image":
            guard let target = canvas(int(0)) else { return .int(-1) }
            guard let source = image(int(1)) else { return .int(-2) }
            return .int(target.draw(source, from: rect(2), in: rect(6)) ? 0 : -4)
        case "draw_image":
            guard let target = canvas(int(0)) else { return .int(-1) }
            guard let source = image(int(1)) else { return .int(-2) }
            return .int(target.draw(source, in: rect(2)) ? 0 : -4)
        case "fill", "stroke", "draw_text":
            return .int(canvas(int(0)) == nil ? -1 : 0)
        case "get_image":
            guard let made = canvas(int(0))?.image() else { return .int(-1) }
            return .int(Int64(store(.image(made))))
        case "new_font", "load_font", "system_font":
            return .int(Int64(store(.font(12))))
        case "new_image":
            guard let bytes = memory?.read(int(0), int(1)), let made = AidokuCanvas.image(from: bytes) else { return .int(-3) }
            return .int(Int64(store(.image(made))))
        case "get_image_data":
            guard let found = image(int(0)) else { return .int(-2) }
            guard let data = AidokuCanvas.png(found) else { return .int(-3) }
            return .int(Int64(store(.bytes(Array(data)))))
        case "get_image_width":
            return .float(Double(image(int(0))?.width ?? 0))
        case "get_image_height":
            return .float(Double(image(int(0))?.height ?? 0))
        default:
            return .int(-1)
        }
    }
}
