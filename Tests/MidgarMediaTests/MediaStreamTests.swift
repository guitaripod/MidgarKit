import Foundation
import Testing

@testable import MidgarMedia

@Suite struct MediaStreamTests {
    private let picture = Data((0..<9_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })

    private var said: Data {
        let sketch = picture.base64EncodedString()
        return Data(
            """
            : hello

            event: started
            data: {}

            event: image_edit.partial_image\r
            data: {"type":"image_edit.partial_image","partial_image_index":1,"b64_json":"\(sketch)"}\r
            \r
            event: weather
            data: sunny

            : still here

            event: completed
            data: {"data":[],
            data: "created":1}


            """.utf8)
    }

    private let expected = 4

    @Test func itReadsTheSameWhereverTheNetworkCutsIt() throws {
        for size in [1, 2, 3, 7, 100, 1_024, 65_536] {
            var parser = MediaStreamParser()
            var frames: [MediaStreamFrame] = []
            var start = 0
            while start < said.count {
                let end = min(start + size, said.count)
                frames += parser.read(said[start..<end])
                start = end
            }
            #expect(frames.count == expected)
            let updates = frames.compactMap(MediaStreamUpdate.init)
            #expect(updates.count == 3 && updates[0] == .started && updates[1] == .sketch(picture, index: 1))
            guard case .finished(let answer) = updates[2] else { return #expect(Bool(false)) }
            #expect(try JSONSerialization.jsonObject(with: answer) is [String: Any])
        }
    }

    @Test func anErrorKeepsItsStatusAndItsAnswer() {
        var parser = MediaStreamParser()
        let frames = parser.read(Data("event: error\ndata: {\"status\":402,\"error\":{\"code\":\"insufficient_credits\"}}\n\n".utf8))
        guard case .failed(402, let body) = frames.first.flatMap(MediaStreamUpdate.init) else { return #expect(Bool(false)) }
        #expect(String(decoding: body, as: UTF8.self).contains("insufficient_credits"))
    }

    @Test func anEventTooLargeToBeAPictureIsPassedOverAndTheNextIsRead() {
        var parser = MediaStreamParser(ceiling: 1_000)
        let frames = parser.read(Data("event: sketch\ndata: \(String(repeating: "x", count: 5_000))\n\nevent: started\ndata: {}\n\n".utf8))
        #expect(frames.map(\.event) == ["started"])
    }

    @Test func aSketchThatIsNoPictureIsNothing() {
        #expect(MediaStreamUpdate(MediaStreamFrame(event: "sketch", data: Data(#"{"b64_json":""}"#.utf8))) == nil)
        #expect(MediaStreamUpdate(MediaStreamFrame(event: "sketch", data: Data("{}".utf8))) == nil)
    }
}
