import Foundation

/// What a service that makes pictures says while it does.
public enum MediaStreamUpdate: Sendable, Equatable {
    /// It has begun, and what it makes is kept even if nobody stays.
    case started
    /// The picture so far, as the bytes of an image file, and which one of them it is.
    case sketch(Data, index: Int)
    /// All of it, as the same answer the service gives somebody who does not watch.
    case finished(Data)
    /// It could not be made: the status and the answer somebody who does not watch would have been given.
    case failed(status: Int, body: Data)

    private struct Sketch: Decodable {
        var b64_json: String
        var partial_image_index: Int?
    }

    private struct Failure: Decodable { var status: Int }

    /// Reads an event, whether it was named by OpenAI or by Midgar's own service. An event nobody here knows is nothing.
    public init?(_ frame: MediaStreamFrame) {
        switch frame.event {
        case "started": self = .started
        case "sketch", "image_generation.partial_image", "image_edit.partial_image":
            guard let sketch = try? JSONDecoder().decode(Sketch.self, from: frame.data),
                let bytes = Data(base64Encoded: sketch.b64_json), !bytes.isEmpty
            else { return nil }
            self = .sketch(bytes, index: sketch.partial_image_index ?? 0)
        case "completed": self = .finished(frame.data)
        case "error":
            let status = (try? JSONDecoder().decode(Failure.self, from: frame.data))?.status ?? 500
            self = .failed(status: status, body: frame.data)
        default: return nil
        }
    }

    public var isLast: Bool {
        switch self {
        case .finished, .failed: true
        case .started, .sketch: false
        }
    }
}
