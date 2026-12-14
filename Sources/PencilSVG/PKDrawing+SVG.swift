import CoreGraphics
import Foundation
import PencilKit

/// Settings for `PKDrawing.svg(options:)`.
public struct SVGOptions {
    /// The part of the drawing to show. `nil` fits the ink.
    public var frame: CGRect?
    /// Space added on every side of the frame, in points.
    public var padding: CGFloat = 0
    /// A CSS colour painted behind the ink, such as `"white"`. `nil` leaves it transparent.
    public var background: String?
    /// How far, in points, outlines may stray from the exact shape.
    public var tolerance: CGFloat = 0.05
    /// Digits kept after the decimal point.
    public var decimals = 2

    public init(frame: CGRect? = nil, padding: CGFloat = 0, background: String? = nil,
                tolerance: CGFloat = 0.05, decimals: Int = 2) {
        self.frame = frame
        self.padding = padding
        self.background = background
        self.tolerance = tolerance
        self.decimals = decimals
    }
}

extension PKDrawing {
    /// The drawing as a standalone SVG document, one filled `<path>` per stroke.
    public func svg(options: SVGOptions = SVGOptions()) -> String {
        let number = NumberFormat(decimals: options.decimals)
        var body = "", clips = ""

        for (index, stroke) in strokes.enumerated() {
            let data = number.pathData(stroke.outline(tolerance: options.tolerance))
            guard !data.isEmpty, let color = SVGColor(stroke.ink.color) else { continue }
            let opacity = color.alpha * stroke.flatOpacity
            guard opacity > 0 else { continue }

            var attributes = "fill=\"\(color.hex)\""
            if opacity < 0.999 { attributes += " fill-opacity=\"\(NumberFormat(decimals: 3).string(opacity))\"" }
            if InkStyle(stroke.ink.inkType).multiplies { attributes += " style=\"mix-blend-mode:multiply\"" }
            if let mask = stroke.maskPath {
                clips += "<clipPath id=\"mask\(index)\"><path\(mask.evenOdd ? " clip-rule=\"evenodd\"" : "") d=\"\(number.pathData(mask.path))\"/></clipPath>\n"
                attributes += " clip-path=\"url(#mask\(index))\""
            }
            body += "<path \(attributes) d=\"\(data)\"/>\n"
        }

        var frame = options.frame ?? bounds
        if frame.isNull || frame.isInfinite || ![frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite) {
            frame = .zero
        }
        let padding = options.padding.isFinite ? options.padding : 0
        let x = number.string(frame.minX - padding), y = number.string(frame.minY - padding)
        let width = number.string(max(0, frame.width + 2 * padding))
        let height = number.string(max(0, frame.height + 2 * padding))

        var svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(width)\" height=\"\(height)\" "
            + "viewBox=\"\(x) \(y) \(width) \(height)\">\n"
        if !clips.isEmpty { svg += "<defs>\n\(clips)</defs>\n" }
        if let background = options.background {
            svg += "<rect x=\"\(x)\" y=\"\(y)\" width=\"\(width)\" height=\"\(height)\" fill=\"\(escaped(background))\"/>\n"
        }
        return svg + body + "</svg>\n"
    }
}

private func escaped(_ text: String) -> String {
    text.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "\"", with: "&quot;")
        .replacingOccurrences(of: "<", with: "&lt;")
}

extension PKStroke {
    /// The part of the stroke left after erasing, in drawing coordinates.
    fileprivate var maskPath: (path: CGPath, evenOdd: Bool)? {
        guard let mask else { return nil }
        var transform = transform
        return mask.asCGPath.copy(using: &transform).map { ($0, mask.isEvenOdd) }
    }
}

#if canImport(UIKit)
import UIKit
private typealias PlatformColor = UIColor
extension UIBezierPath {
    fileprivate var asCGPath: CGPath { cgPath }
    fileprivate var isEvenOdd: Bool { usesEvenOddFillRule }
}
#else
import AppKit
private typealias PlatformColor = NSColor
extension NSBezierPath {
    fileprivate var isEvenOdd: Bool { windingRule == .evenOdd }

    /// `NSBezierPath.cgPath` needs macOS 14.
    fileprivate var asCGPath: CGPath {
        let path = CGMutablePath()
        var points = [NSPoint](repeating: .zero, count: 3)
        for index in 0..<elementCount {
            switch element(at: index, associatedPoints: &points) {
            case .moveTo: path.move(to: points[0])
            case .lineTo: path.addLine(to: points[0])
            case .curveTo, .cubicCurveTo: path.addCurve(to: points[2], control1: points[0], control2: points[1])
            case .quadraticCurveTo: path.addQuadCurve(to: points[1], control: points[0])
            case .closePath: path.closeSubpath()
            @unknown default: break
            }
        }
        return path
    }
}
#endif

private struct SVGColor {
    var hex: String
    var alpha: CGFloat

    init?(_ color: PlatformColor) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let parts = color.cgColor.converted(to: space, intent: .defaultIntent, options: nil)?.components,
              parts.count == 4 else { return nil }
        let bytes = parts.prefix(3).map { Int((min(1, max(0, $0)) * 255).rounded()) }
        hex = String(format: "#%02x%02x%02x", bytes[0], bytes[1], bytes[2])
        alpha = min(1, max(0, parts[3]))
    }
}

/// Short, locale-independent numbers.
struct NumberFormat {
    private let decimals: Int
    private let scale: CGFloat

    init(decimals: Int) {
        self.decimals = min(6, max(0, decimals))
        scale = pow(10, CGFloat(self.decimals))
    }

    func string(_ value: CGFloat) -> String {
        guard value.isFinite, abs(value) < 1e12 else { return "0" }
        let scaled = Int((value * scale).rounded()), divisor = Int(scale)
        let whole = abs(scaled) / divisor, part = abs(scaled) % divisor
        var text = (scaled < 0 ? "-" : "") + String(whole)
        if part > 0 {
            var digits = String(part)
            digits = String(repeating: "0", count: decimals - digits.count) + digits
            while digits.hasSuffix("0") { digits.removeLast() }
            text += "." + digits
        }
        return text
    }

    func pathData(_ path: CGPath) -> String {
        var data = ""
        func add(_ command: String, _ points: UnsafeMutablePointer<CGPoint>, _ count: Int) {
            data += command + (0..<count).map { "\(string(points[$0].x)) \(string(points[$0].y))" }.joined(separator: " ")
        }
        path.applyWithBlock { pointer in
            let element = pointer.pointee
            switch element.type {
            case .moveToPoint: add("M", element.points, 1)
            case .addLineToPoint: add("L", element.points, 1)
            case .addQuadCurveToPoint: add("Q", element.points, 2)
            case .addCurveToPoint: add("C", element.points, 3)
            case .closeSubpath: data += "Z"
            @unknown default: break
            }
        }
        return data
    }
}
