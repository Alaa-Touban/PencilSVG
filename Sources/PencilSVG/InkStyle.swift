import CoreGraphics
import PencilKit

/// How one ink turns a stored `PKStrokePoint` into the mark PencilKit draws.
///
/// `PKStrokePoint.size` is not the drawn width. The numbers here were measured
/// by rendering strokes with `PKDrawing.image(from:scale:)` and counting pixels.
struct InkStyle {
    /// Full width of the nib along its long axis, for a stored size.
    var nibLength: (CGFloat) -> CGFloat
    /// Short axis divided by long axis. `nil` means "use the stored size's own ratio".
    var nibRatio: CGFloat?
    /// Whether the nib turns with the pencil's azimuth.
    var followsAzimuth: Bool
    /// Opacity of the finished stroke for an average stored point opacity.
    var opacity: (CGFloat) -> CGFloat
    /// Whether the ink darkens what is underneath it, like a highlighter.
    var multiplies: Bool

    init(_ type: PKInk.InkType) {
        // Raw values, so inks newer than the deployment target still match.
        switch type.rawValue {
        case "com.apple.ink.fountainpen":
            self.init(nibLength: Self.solidWidth, nibRatio: 0.25, followsAzimuth: true,
                      opacity: { _ in 1 }, multiplies: false)
        case "com.apple.ink.reedcalligraphy":
            self.init(nibLength: { $0 * 1.75 }, nibRatio: 0.13, followsAzimuth: true,
                      opacity: { _ in 1 }, multiplies: false)
        case "com.apple.ink.marker":
            self.init(nibLength: { $0 * 1.5 }, nibRatio: 1 / 3, followsAzimuth: true,
                      opacity: { 0.9 * (1 - (1 - $0) * (1 - $0)) }, multiplies: true)
        case "com.apple.ink.pencil":
            self.init(nibLength: { $0 * 1.72 }, nibRatio: nil, followsAzimuth: false,
                      opacity: { $0 }, multiplies: false)
        case "com.apple.ink.watercolor":
            self.init(nibLength: { $0 * 1.63 }, nibRatio: nil, followsAzimuth: false,
                      opacity: { $0 }, multiplies: false)
        case "com.apple.ink.crayon":
            self.init(nibLength: { $0 * 1.38 }, nibRatio: nil, followsAzimuth: false,
                      opacity: { 0.85 * $0 }, multiplies: false)
        default: // pen, monoline, and anything not known yet
            self.init(nibLength: Self.solidWidth, nibRatio: nil, followsAzimuth: false,
                      opacity: { _ in 1 }, multiplies: false)
        }
    }

    private init(nibLength: @escaping (CGFloat) -> CGFloat, nibRatio: CGFloat?, followsAzimuth: Bool,
                 opacity: @escaping (CGFloat) -> CGFloat, multiplies: Bool) {
        self.nibLength = nibLength
        self.nibRatio = nibRatio
        self.followsAzimuth = followsAzimuth
        self.opacity = opacity
        self.multiplies = multiplies
    }

    /// Pen, monoline and fountain pen draw nothing at size 2 and gain two points
    /// of width for every point of size after that.
    private static func solidWidth(_ size: CGFloat) -> CGFloat { max(0, 2 * size - 4) }

    /// The nib at one point, or `nil` when PencilKit would draw nothing there.
    func nib(at point: PKStrokePoint) -> Nib? {
        let width = point.size.width, height = point.size.height
        let long = max(width, height), short = min(width, height)
        guard point.location.x.isFinite, point.location.y.isFinite, long.isFinite, long > 0 else { return nil }
        let length = nibLength(long)
        guard length > 0 else { return nil }
        let ratio = nibRatio ?? max(0.01, short / long)
        // Without azimuth, PencilKit lays the stored width along y and the height along x.
        let angle = followsAzimuth ? point.azimuth : (width >= height ? .pi / 2 : 0)
        return Nib(center: point.location, long: length / 2, short: length / 2 * ratio,
                   angle: angle.isFinite ? angle : 0)
    }
}
