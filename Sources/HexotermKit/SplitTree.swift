import CoreGraphics
import Foundation

/// How the two halves of a split sit next to each other.
public enum SplitAxis: String, Codable, Sendable {
    /// Side by side, with a vertical divider line.
    case horizontal
    /// Stacked, with a horizontal divider line.
    case vertical
}

public enum Direction: Sendable {
    case left, right, up, down
}

/// A binary tree of panes. Coordinates grow rightward and downward.
public indirect enum SplitNode: Codable, Equatable, Sendable {
    case leaf(UUID)
    case split(axis: SplitAxis, ratio: Double, first: SplitNode, second: SplitNode)
}

public struct SplitLayout: Sendable {
    public struct Divider: Sendable {
        /// Child indexes (0 or 1) from the root to the split this divider belongs to.
        public var path: [Int]
        public var axis: SplitAxis
        public var frame: CGRect
        /// The rectangle of the whole split, used to turn a drag into a ratio.
        public var container: CGRect
    }

    public var panes: [UUID: CGRect] = [:]
    public var dividers: [Divider] = []
}

extension SplitNode {
    public static let ratioRange = 0.1...0.9

    public var leaves: [UUID] {
        switch self {
        case .leaf(let id): [id]
        case .split(_, _, let first, let second): first.leaves + second.leaves
        }
    }

    public func contains(_ id: UUID) -> Bool {
        switch self {
        case .leaf(let leaf): leaf == id
        case .split(_, _, let first, let second): first.contains(id) || second.contains(id)
        }
    }

    /// Splits the pane target in two and puts new in the second half (or the first, with before).
    public func inserting(_ new: UUID, beside target: UUID, axis: SplitAxis, before: Bool = false) -> SplitNode {
        switch self {
        case .leaf(let id):
            guard id == target else { return self }
            return before
                ? .split(axis: axis, ratio: 0.5, first: .leaf(new), second: self)
                : .split(axis: axis, ratio: 0.5, first: self, second: .leaf(new))
        case .split(let splitAxis, let ratio, let first, let second):
            return .split(
                axis: splitAxis,
                ratio: ratio,
                first: first.inserting(new, beside: target, axis: axis, before: before),
                second: second.inserting(new, beside: target, axis: axis, before: before)
            )
        }
    }

    /// Removes a pane; its sibling takes over the freed space. Nil when the tree becomes empty.
    public func removing(_ id: UUID) -> SplitNode? {
        switch self {
        case .leaf(let leaf):
            return leaf == id ? nil : self
        case .split(let axis, let ratio, let first, let second):
            switch (first.removing(id), second.removing(id)) {
            case (nil, nil): return nil
            case (let kept?, nil): return kept
            case (nil, let kept?): return kept
            case (let a?, let b?): return .split(axis: axis, ratio: ratio, first: a, second: b)
            }
        }
    }

    public func settingRatio(_ newRatio: Double, at path: ArraySlice<Int>) -> SplitNode {
        guard case .split(let axis, let ratio, let first, let second) = self else { return self }
        guard let head = path.first else {
            let clamped = min(max(newRatio, Self.ratioRange.lowerBound), Self.ratioRange.upperBound)
            return .split(axis: axis, ratio: clamped, first: first, second: second)
        }
        let rest = path.dropFirst()
        return head == 0
            ? .split(axis: axis, ratio: ratio, first: first.settingRatio(newRatio, at: rest), second: second)
            : .split(axis: axis, ratio: ratio, first: first, second: second.settingRatio(newRatio, at: rest))
    }

    public func layout(in rect: CGRect, gap: CGFloat = 1) -> SplitLayout {
        var result = SplitLayout()
        place(in: rect, gap: gap, path: [], into: &result)
        return result
    }

    private func place(in rect: CGRect, gap: CGFloat, path: [Int], into result: inout SplitLayout) {
        switch self {
        case .leaf(let id):
            result.panes[id] = rect
        case .split(let axis, let ratio, let first, let second):
            let a: CGRect, b: CGRect, divider: CGRect
            switch axis {
            case .horizontal:
                let width = max(0, ((rect.width - gap) * ratio).rounded())
                a = CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height)
                divider = CGRect(x: a.maxX, y: rect.minY, width: gap, height: rect.height)
                b = CGRect(x: divider.maxX, y: rect.minY, width: max(0, rect.maxX - divider.maxX), height: rect.height)
            case .vertical:
                let height = max(0, ((rect.height - gap) * ratio).rounded())
                a = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: height)
                divider = CGRect(x: rect.minX, y: a.maxY, width: rect.width, height: gap)
                b = CGRect(x: rect.minX, y: divider.maxY, width: rect.width, height: max(0, rect.maxY - divider.maxY))
            }
            result.dividers.append(.init(path: path, axis: axis, frame: divider, container: rect))
            first.place(in: a, gap: gap, path: path + [0], into: &result)
            second.place(in: b, gap: gap, path: path + [1], into: &result)
        }
    }

    /// The pane that touches id on the given side, preferring the one sharing the longest edge.
    public func neighbor(of id: UUID, toward direction: Direction) -> UUID? {
        let frames = layout(in: CGRect(x: 0, y: 0, width: 10_000, height: 10_000), gap: 0).panes
        guard let source = frames[id] else { return nil }
        var best: (id: UUID, overlap: CGFloat)?
        for leaf in leaves where leaf != id {
            guard let frame = frames[leaf] else { continue }
            let touches: Bool
            let overlap: CGFloat
            switch direction {
            case .left:
                touches = abs(frame.maxX - source.minX) < 0.5
                overlap = min(frame.maxY, source.maxY) - max(frame.minY, source.minY)
            case .right:
                touches = abs(frame.minX - source.maxX) < 0.5
                overlap = min(frame.maxY, source.maxY) - max(frame.minY, source.minY)
            case .up:
                touches = abs(frame.maxY - source.minY) < 0.5
                overlap = min(frame.maxX, source.maxX) - max(frame.minX, source.minX)
            case .down:
                touches = abs(frame.minY - source.maxY) < 0.5
                overlap = min(frame.maxX, source.maxX) - max(frame.minX, source.minX)
            }
            if touches, overlap > 0, overlap > (best?.overlap ?? 0) {
                best = (leaf, overlap)
            }
        }
        return best?.id
    }
}
