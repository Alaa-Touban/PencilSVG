import CoreGraphics

/// Builds the filled shape swept out by a moving nib.
///
/// Where the stroke bends gently, the shape is a ribbon between two rails. Where
/// it turns tighter than the nib is wide, the inner rail would double back, so
/// those steps use the convex hull of neighbouring nibs instead. All pieces wind
/// the same way and are meant to be filled together with the nonzero rule.
enum Outline {
    static func path(sweeping input: [Nib], tolerance: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let nibs = withoutRepeats(input)
        guard let first = nibs.first else { return path }
        guard nibs.count > 1 else {
            first.appendEllipse(to: path)
            return path
        }

        let last = nibs.count - 1
        let directions = (0..<last).map { unit(from: nibs[$0].center, to: nibs[$0 + 1].center) }
        // A corner too sharp for one shared normal.
        let isCorner = (0...last).map { i in
            i > 0 && i < last && dot(directions[i - 1], directions[i]) < 0.8
        }
        func normal(at i: Int, segment: Int) -> CGVector {
            let d: CGVector
            if i == 0 || i == last || isCorner[i] {
                d = directions[segment]
            } else {
                let a = directions[i - 1], b = directions[i]
                let length = hypot(a.dx + b.dx, a.dy + b.dy)
                d = CGVector(dx: (a.dx + b.dx) / length, dy: (a.dy + b.dy) / length)
            }
            return CGVector(dx: -d.dy, dy: d.dx)
        }
        let isRibbon = (0..<last).map { s -> Bool in
            let n0 = normal(at: s, segment: s), n1 = normal(at: s + 1, segment: s)
            func advances(_ sign: CGFloat) -> Bool {
                let a = nibs[s].support(scaled(n0, sign)), b = nibs[s + 1].support(scaled(n1, sign))
                return dot(CGVector(dx: b.x - a.x, dy: b.y - a.y), directions[s]) > 0
            }
            return advances(1) && advances(-1)
        }

        var segment = 0
        while segment < last {
            guard isRibbon[segment] else {
                appendHull(nibs[segment], nibs[segment + 1], tolerance: tolerance, to: path)
                segment += 1
                continue
            }
            var end = segment + 1
            while end < last, isRibbon[end], !isCorner[end] { end += 1 }

            var left: [CGPoint] = [], right: [CGPoint] = []
            for i in segment...end {
                let n = normal(at: i, segment: i == end ? end - 1 : i)
                left.append(nibs[i].support(n))
                right.append(nibs[i].support(scaled(n, -1)))
            }
            left = simplified(left, tolerance: tolerance)
            right = simplified(right, tolerance: tolerance)

            path.move(to: left[0])
            left.dropFirst().forEach { path.addLine(to: $0) }
            if end == last {
                nibs[end].appendArc(from: nibs[end].parameter(facing: normal(at: end, segment: end - 1)),
                                    sweep: .pi, to: path)
            } else {
                path.addLine(to: right[right.count - 1])
            }
            right.dropLast().reversed().forEach { path.addLine(to: $0) }
            if segment == 0 {
                let back = scaled(normal(at: 0, segment: 0), -1)
                nibs[0].appendArc(from: nibs[0].parameter(facing: back), sweep: .pi, to: path)
            }
            path.closeSubpath()
            // Round the join with whatever comes next. A hull covers its own ends.
            if end < last, isRibbon[end] { nibs[end].appendEllipse(to: path) }
            segment = end
        }
        return path
    }

    /// Merges samples that sit on top of each other, keeping the wider nib.
    private static func withoutRepeats(_ nibs: [Nib]) -> [Nib] {
        var result: [Nib] = []
        for nib in nibs {
            if let previous = result.last,
               hypot(previous.center.x - nib.center.x, previous.center.y - nib.center.y) < 0.001 {
                if nib.long > previous.long { result[result.count - 1] = nib }
            } else {
                result.append(nib)
            }
        }
        return result
    }

    private static func appendHull(_ a: Nib, _ b: Nib, tolerance: CGFloat, to path: CGMutablePath) {
        let radius = max(a.long, b.long, tolerance)
        let count = min(64, max(12, Int((.pi / acos(max(0, 1 - tolerance / radius))).rounded(.up))))
        var points: [CGPoint] = []
        for i in 0..<count {
            let t = 2 * .pi * CGFloat(i) / CGFloat(count)
            points.append(a.rim(t))
            points.append(b.rim(t))
        }
        points.sort { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        func chain(_ points: [CGPoint]) -> [CGPoint] {
            var hull: [CGPoint] = []
            for p in points {
                while hull.count > 1 {
                    let o = hull[hull.count - 2], q = hull[hull.count - 1]
                    // Keeps only turns in the package's one winding direction.
                    if (q.x - o.x) * (p.y - o.y) - (q.y - o.y) * (p.x - o.x) < 0 { break }
                    hull.removeLast()
                }
                hull.append(p)
            }
            return Array(hull.dropLast())
        }
        path.addLines(between: chain(points) + chain(points.reversed()))
        path.closeSubpath()
    }

    /// Ramer-Douglas-Peucker, without recursion.
    static func simplified(_ points: [CGPoint], tolerance: CGFloat) -> [CGPoint] {
        guard points.count > 2, tolerance > 0 else { return points }
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true
        var stack = [(0, points.count - 1)]
        while let (start, end) = stack.popLast() {
            guard end - start > 1 else { continue }
            var worst = tolerance, index = -1
            for i in (start + 1)..<end {
                let d = distance(points[i], points[start], points[end])
                if d > worst { (worst, index) = (d, i) }
            }
            guard index > 0 else { continue }
            keep[index] = true
            stack.append((start, index))
            stack.append((index, end))
        }
        return zip(points, keep).compactMap { $1 ? $0 : nil }
    }

    private static func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y, square = dx * dx + dy * dy
        let t = square > 0 ? min(1, max(0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / square)) : 0
        return hypot(p.x - a.x - t * dx, p.y - a.y - t * dy)
    }

    private static func unit(from a: CGPoint, to b: CGPoint) -> CGVector {
        let length = hypot(b.x - a.x, b.y - a.y)
        return CGVector(dx: (b.x - a.x) / length, dy: (b.y - a.y) / length)
    }

    private static func dot(_ a: CGVector, _ b: CGVector) -> CGFloat { a.dx * b.dx + a.dy * b.dy }
    private static func scaled(_ v: CGVector, _ s: CGFloat) -> CGVector { CGVector(dx: v.dx * s, dy: v.dy * s) }
}
