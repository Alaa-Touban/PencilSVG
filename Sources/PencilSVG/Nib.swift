import CoreGraphics

/// An elliptical pen tip pressed onto the page at one moment of a stroke.
struct Nib {
    var center: CGPoint
    /// Half the long axis.
    var long: CGFloat
    /// Half the short axis.
    var short: CGFloat
    /// Direction of the long axis, in radians.
    var angle: CGFloat

    private var axis: CGVector { CGVector(dx: cos(angle), dy: sin(angle)) }

    /// The point on the rim at an ellipse parameter (not a true angle).
    func rim(_ parameter: CGFloat) -> CGPoint {
        let u = axis, x = long * cos(parameter), y = short * sin(parameter)
        return CGPoint(x: center.x + x * u.dx - y * u.dy, y: center.y + x * u.dy + y * u.dx)
    }

    /// The parameter of the rim point farthest in `direction`.
    func parameter(facing direction: CGVector) -> CGFloat {
        let u = axis
        return atan2(short * (direction.dy * u.dx - direction.dx * u.dy),
                     long * (direction.dx * u.dx + direction.dy * u.dy))
    }

    func support(_ direction: CGVector) -> CGPoint { rim(parameter(facing: direction)) }

    /// Appends the rim from `start`, sweeping by `-sweep`, as cubic curves.
    /// The path must already be at `rim(start)`. Every outline in this package
    /// winds in this one direction, so overlaps add up and never cut holes.
    func appendArc(from start: CGFloat, sweep: CGFloat, to path: CGMutablePath) {
        let pieces = max(1, Int((sweep / (.pi / 2)).rounded(.up)))
        let step = -sweep / CGFloat(pieces), k = 4 / 3 * tan(step / 4)
        let u = axis
        func tangent(_ t: CGFloat) -> CGVector {
            let x = -long * sin(t), y = short * cos(t)
            return CGVector(dx: x * u.dx - y * u.dy, dy: x * u.dy + y * u.dx)
        }
        for index in 0..<pieces {
            let a = start + CGFloat(index) * step, b = a + step
            let p = rim(a), q = rim(b), ta = tangent(a), tb = tangent(b)
            path.addCurve(to: q,
                          control1: CGPoint(x: p.x + k * ta.dx, y: p.y + k * ta.dy),
                          control2: CGPoint(x: q.x - k * tb.dx, y: q.y - k * tb.dy))
        }
    }

    func appendEllipse(to path: CGMutablePath) {
        path.move(to: rim(0))
        appendArc(from: 0, sweep: 2 * .pi, to: path)
        path.closeSubpath()
    }
}
