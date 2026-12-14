#if os(macOS)
import AppKit
import PencilKit
import XCTest
@testable import PencilSVG

/// Renders each drawing twice, once with PencilKit and once from the exported
/// SVG, and checks that the same pixels are inked.
final class PencilSVGTests: XCTestCase {
    private let frame = CGRect(x: 0, y: 0, width: 200, height: 200)

    private func stroke(_ type: PKInk.InkType = .pen, color: NSColor = .black, transform: CGAffineTransform = .identity,
                        mask: NSBezierPath? = nil, count: Int = 60,
                        _ point: (CGFloat) -> (x: CGFloat, y: CGFloat, size: CGFloat, azimuth: CGFloat)) -> PKStroke {
        let points = (0..<count).map { i -> PKStrokePoint in
            let p = point(count > 1 ? CGFloat(i) / CGFloat(count - 1) : 0)
            return PKStrokePoint(location: CGPoint(x: p.x, y: p.y), timeOffset: Double(i) / 60,
                                 size: CGSize(width: p.size, height: p.size), opacity: 1, force: 1,
                                 azimuth: p.azimuth, altitude: .pi / 3)
        }
        return PKStroke(ink: PKInk(type, color: color),
                        path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSince1970: 0)),
                        transform: transform, mask: mask)
    }

    private func alpha(_ image: NSImage, scale: CGFloat) throws -> [UInt8] {
        let width = Int(frame.width * scale), height = Int(frame.height * scale)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        context.flush()
        return stride(from: 3, to: bytes.count, by: 4).map { bytes[$0] }
    }

    /// Shared inked pixels divided by all inked pixels: 1 is a perfect match.
    private func overlap(_ strokes: [PKStroke], threshold: UInt8 = 127) throws -> Double {
        let drawing = PKDrawing(strokes: strokes), scale: CGFloat = 4
        let expected = try alpha(drawing.image(from: frame, scale: scale), scale: scale)
        let svg = drawing.svg(options: SVGOptions(frame: frame))
        let actual = try alpha(XCTUnwrap(NSImage(data: Data(svg.utf8))), scale: scale)
        var both = 0, either = 0
        for (a, b) in zip(expected, actual) {
            if a > threshold && b > threshold { both += 1 }
            if a > threshold || b > threshold { either += 1 }
        }
        XCTAssertGreaterThan(either, 0, "nothing was drawn")
        return Double(both) / Double(max(1, either))
    }

    private func wave(_ t: CGFloat, size: CGFloat = 5) -> (x: CGFloat, y: CGFloat, size: CGFloat, azimuth: CGFloat) {
        (20 + 160 * t, 100 + 50 * sin(t * 4 * .pi), size, 0.6)
    }

    func testSolidInksMatchPencilKit() throws {
        var types: [PKInk.InkType] = [.pen]
        if #available(macOS 14, *) { types += [.monoline, .fountainPen] }
        for type in types {
            for size in [3, 5, 9] as [CGFloat] {
                let score = try overlap([stroke(type) { self.wave($0, size: size) }])
                print("\(type.rawValue) size \(size): \(score)")
                XCTAssertGreaterThan(score, 0.95, "\(type.rawValue) size \(size)")
            }
        }
    }

    func testChangingWidth() throws {
        XCTAssertGreaterThan(try overlap([stroke { self.wave($0, size: 3 + 9 * $0) }]), 0.97)
    }

    func testTurnsTighterThanThePen() throws {
        let curl = stroke { t in
            let x: CGFloat = 100 + 4 * cos(t * 12) + 60 * t
            let y: CGFloat = 100 + 4 * sin(t * 12)
            return (x, y, 10, 0)
        }
        XCTAssertGreaterThan(try overlap([curl]), 0.97)
        let zigzag = stroke(count: 24) { t in
            let step = Int((t * 23).rounded()) // three equal points make a true corner
            return (20 + CGFloat(step / 3) * 22, step / 3 % 2 == 0 ? 40 : 160, 8, 0)
        }
        XCTAssertGreaterThan(try overlap([zigzag]), 0.97)
    }

    func testSelfCrossingStrokeHasNoHoles() throws {
        let loops = stroke(count: 120) { t in
            let radius: CGFloat = 70 * (1 - t / 2)
            return (100 + radius * cos(t * 20), 100 + radius * sin(t * 20), 8, 0)
        }
        XCTAssertGreaterThan(try overlap([loops]), 0.97)
    }

    func testFountainPenTurnsWithAzimuth() throws {
        guard #available(macOS 14, *) else { throw XCTSkip("needs the fountain pen ink") }
        XCTAssertGreaterThan(try overlap([stroke(.fountainPen) { t in
            let angle: CGFloat = t * 2 * .pi
            return (100 + 60 * cos(angle), 100 + 60 * sin(angle), 8, t * 2)
        }]), 0.95)
    }

    func testDot() throws {
        XCTAssertGreaterThan(try overlap([stroke(count: 1) { _ in (100, 100, 12, 0) }]), 0.97)
    }

    func testTransformAndMask() throws {
        let transform = CGAffineTransform(translationX: 30, y: -20).rotated(by: 0.3).scaledBy(x: 1.2, y: 0.8)
        let mask = NSBezierPath(ovalIn: CGRect(x: 40, y: 40, width: 90, height: 120))
        XCTAssertGreaterThan(try overlap([stroke(transform: transform) { self.wave($0) }]), 0.95)
        XCTAssertGreaterThan(try overlap([stroke(mask: mask) { self.wave($0) }]), 0.95)
        XCTAssertGreaterThan(try overlap([stroke(transform: transform, mask: mask) { self.wave($0) }]), 0.95)
    }

    func testMaskWithHole() throws {
        for rule in [NSBezierPath.WindingRule.nonZero, .evenOdd] {
            let mask = NSBezierPath(rect: frame)
            mask.append(NSBezierPath(ovalIn: CGRect(x: 60, y: 40, width: 80, height: 120)))
            mask.windingRule = rule
            let masked = stroke(mask: mask) { self.wave($0, size: 8) }
            XCTAssertGreaterThan(try overlap([masked]), 0.95, "rule \(rule.rawValue)")
        }
    }

    func testTexturedInksAreClose() throws {
        var types: [PKInk.InkType] = [.pencil, .marker]
        if #available(macOS 14, *) { types += [.watercolor, .crayon] }
        // By name, so this also compiles with an SDK older than the reed pen.
        if #available(macOS 26, *), let reed = PKInk.InkType(rawValue: "com.apple.ink.reedcalligraphy") {
            types.append(reed)
        }
        for type in types {
            let score = try overlap([stroke(type) { self.wave($0, size: 12) }], threshold: 60)
            print("\(type.rawValue): \(score)")
            XCTAssertGreaterThan(score, 0.75, type.rawValue)
        }
    }

    func testSizesPencilKitDoesNotDraw() {
        let drawing = PKDrawing(strokes: [stroke { self.wave($0, size: 1.5) }])
        XCTAssertFalse(drawing.svg().contains("<path"))
    }

    func testEmptyDrawing() {
        let svg = PKDrawing().svg()
        XCTAssertTrue(svg.contains("viewBox=\"0 0 0 0\""), svg)
        XCTAssertNoThrow(try XMLDocument(xmlString: svg))
    }

    func testDocumentDetails() throws {
        let red = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 0.5)
        let drawing = PKDrawing(strokes: [stroke(color: red) { self.wave($0) }, stroke(.marker) { self.wave($0, size: 12) }])
        let svg = drawing.svg(options: SVGOptions(frame: frame, padding: 10, background: "\"><script>"))
        XCTAssertNoThrow(try XMLDocument(xmlString: svg))
        XCTAssertTrue(svg.contains("viewBox=\"-10 -10 220 220\""))
        XCTAssertTrue(svg.contains("fill=\"#ff0000\" fill-opacity=\"0.5\""))
        XCTAssertTrue(svg.contains("mix-blend-mode:multiply"))
        XCTAssertFalse(svg.contains("<script"))
    }

    func testNumbers() {
        let format = NumberFormat(decimals: 2)
        XCTAssertEqual([1, -0.001, 0.05, -3.456, 10.5, .nan].map(format.string), ["1", "0", "0.05", "-3.46", "10.5", "0"])
    }
}
#endif
