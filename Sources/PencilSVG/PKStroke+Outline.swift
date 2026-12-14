import CoreGraphics
import PencilKit

extension PKStroke {
    /// The stroke's inked shape as a filled outline, in drawing coordinates.
    ///
    /// Fill it with the nonzero winding rule. The stroke's transform is applied;
    /// its mask is not, so clip to `mask` yourself if the stroke has one.
    ///
    /// - Parameter tolerance: How far, in points, the outline may stray from the
    ///   exact shape. Larger values give fewer path points.
    public func outline(tolerance: CGFloat = 0.05) -> CGPath {
        let style = InkStyle(ink.inkType)
        let tolerance = tolerance.isFinite ? max(0.001, tolerance) : 0.05
        let path = CGMutablePath()
        var run: [Nib] = []
        // The pen lifts wherever the nib is too small to leave a mark.
        func finishRun() {
            if !run.isEmpty { path.addPath(Outline.path(sweeping: run, tolerance: tolerance)) }
            run = []
        }
        for point in sampledPoints() {
            if let nib = style.nib(at: point) { run.append(nib) } else { finishRun() }
        }
        finishRun()
        var transform = transform
        return path.copy(using: &transform) ?? path
    }

    /// Opacity of the whole stroke, including the ink colour's own alpha.
    var flatOpacity: CGFloat {
        guard !path.isEmpty else { return 0 }
        let average = path.reduce(0) { $0 + $1.opacity } / CGFloat(path.count)
        return InkStyle(ink.inkType).opacity(min(1, max(0, average)))
    }

    /// Points along the stroke's spline, about half a point apart.
    private func sampledPoints() -> [PKStrokePoint] {
        guard path.count > 1 else { return Array(path) }
        var result = [path.interpolatedPoint(at: 0)]
        for knot in 1..<path.count {
            let start = path.interpolatedPoint(at: CGFloat(knot - 1)).location
            let end = path.interpolatedPoint(at: CGFloat(knot)).location
            let length = hypot(end.x - start.x, end.y - start.y)
            let steps = length.isFinite ? Int(min(256, max(4, (length * 2).rounded(.up)))) : 4
            for step in 1...steps {
                result.append(path.interpolatedPoint(at: CGFloat(knot - 1) + CGFloat(step) / CGFloat(steps)))
            }
        }
        return result
    }
}
