import Foundation

/// One thing a service said while it was making something.
public struct MediaStreamFrame: Sendable, Equatable {
    public var event: String
    public var data: Data

    public init(event: String, data: Data) {
        self.event = event
        self.data = data
    }
}

/// Reads server-sent events out of whatever pieces the network cuts them into. It never copies a line it does not keep,
/// because a sketch is a line of a megabyte.
public struct MediaStreamParser: Sendable {
    /// More than this in one event is no picture. The rest of it is passed over.
    private let ceiling: Int
    private var line = Data()
    private var event = ""
    private var data = Data()
    private var isOverfull = false

    public init(ceiling: Int = 48 * 1024 * 1024) { self.ceiling = ceiling }

    private static let newline = UInt8(ascii: "\n"), carriage = UInt8(ascii: "\r")

    /// Takes the next piece in and gives the events it completed.
    public mutating func read(_ piece: Data) -> [MediaStreamFrame] {
        var frames: [MediaStreamFrame] = []
        var start = piece.startIndex
        while start < piece.endIndex {
            guard let end = Self.newline(in: piece, from: start) else {
                take(piece[start...])
                break
            }
            take(piece[start..<end])
            if let frame = endLine() { frames.append(frame) }
            start = end + 1
        }
        return frames
    }

    /// Where the next line ends, looked for as fast as memory is read: a sketch is a megabyte without one.
    private static func newline(in piece: Data, from start: Data.Index) -> Data.Index? {
        piece[start...].withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress, let found = memchr(base, Int32(newline), bytes.count) else { return nil }
            return start + base.distance(to: UnsafeRawPointer(found))
        }
    }

    private mutating func take(_ part: Data) {
        guard !isOverfull else { return }
        guard line.count + part.count + data.count <= ceiling else {
            isOverfull = true
            line = Data()
            data = Data()
            return
        }
        line.append(part)
    }

    private mutating func endLine() -> MediaStreamFrame? {
        defer { line = Data() }
        if line.last == Self.carriage { line.removeLast() }
        guard !line.isEmpty else { return endEvent() }
        guard !isOverfull, let colon = line.firstIndex(of: UInt8(ascii: ":")), colon > line.startIndex else { return nil }
        var value = line[line.index(after: colon)...]
        if value.first == UInt8(ascii: " ") { value = value.dropFirst() }
        switch line[..<colon] {
        case Data("event".utf8): event = String(decoding: value, as: UTF8.self)
        case Data("data".utf8):
            if !data.isEmpty { data.append(Self.newline) }
            data.append(value)
        default: break
        }
        return nil
    }

    private mutating func endEvent() -> MediaStreamFrame? {
        defer { (event, data, isOverfull) = ("", Data(), false) }
        guard !isOverfull, !data.isEmpty else { return nil }
        return MediaStreamFrame(event: event.isEmpty ? "message" : event, data: data)
    }
}
