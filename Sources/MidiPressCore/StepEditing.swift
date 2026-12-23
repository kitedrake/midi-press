import CoreGraphics
import Foundation

/// How the editor shows waits. They're always kept and saved in milliseconds.
public enum WaitUnit: String, CaseIterable, Sendable {
    case milliseconds = "ms"
    case seconds = "s"

    public func value(of milliseconds: Int) -> Double {
        self == .seconds ? Double(milliseconds) / 1000 : Double(milliseconds)
    }

    /// The typed value in milliseconds, to the nearest one and within `range`.
    public func milliseconds(from value: Double, in range: ClosedRange<Int>) -> Int {
        guard !value.isNaN else { return range.lowerBound }
        let ms = (self == .seconds ? value * 1000 : value).rounded()
        return Int(min(Double(range.upperBound), max(Double(range.lowerBound), ms)))
    }

    /// "1500 ms", "1.5 s"
    public func text(_ milliseconds: Int, locale: Locale = .current) -> String {
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...3)).grouping(.never).locale(locale)
        return "\(value(of: milliseconds).formatted(style)) \(rawValue)"
    }
}

/// The arithmetic of dragging a row up or down a list. `rows` are the rows' tops and bottoms as laid out, in order;
/// nothing moves in the data until the drag ends.
public enum RowDrag {
    /// Where the row at `index` ends up once it's `distance` away from its place: it passes a neighbour when its
    /// leading edge crosses that neighbour's middle.
    public static func destination(of index: Int, movedBy distance: CGFloat, rows: [ClosedRange<CGFloat>]) -> Int {
        guard rows.indices.contains(index) else { return index }
        func middle(_ row: ClosedRange<CGFloat>) -> CGFloat { (row.lowerBound + row.upperBound) / 2 }
        if distance > 0 {
            let edge = rows[index].upperBound + distance
            return index + rows[(index + 1)...].prefix { edge > middle($0) }.count
        }
        let edge = rows[index].lowerBound + distance
        return index - rows[..<index].reversed().prefix { edge < middle($0) }.count
    }

    /// How far `row` moves aside to make room while the row at `index` is over `destination`.
    public static func shift(of row: Int, dragging index: Int, to destination: Int, rows: [ClosedRange<CGFloat>]) -> CGFloat {
        guard rows.indices.contains(index), rows.count > 1, row != index else { return 0 }
        let gap = index + 1 < rows.count
            ? rows[index + 1].lowerBound - rows[index].upperBound
            : rows[index].lowerBound - rows[index - 1].upperBound
        let space = rows[index].upperBound - rows[index].lowerBound + gap
        if row > index, row <= destination { return -space }
        if row < index, row >= destination { return space }
        return 0
    }
}
