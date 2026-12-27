import Foundation
import Testing

@testable import MidgarMedia

@MainActor
@Suite struct MediaRunnerTests {
    /// A maker that says what it is told to, when it is told to.
    @MainActor private final class Maker {
        var feeds: [String: AsyncThrowingStream<MediaMaking, any Error>.Continuation] = [:]
        var stopped: [String] = []

        func make(_ job: MediaJob) -> AsyncThrowingStream<MediaMaking, any Error> {
            AsyncThrowingStream { feed in
                feeds[job.id] = feed
                feed.onTermination = { reason in
                    guard case .cancelled = reason else { return }
                    Task { @MainActor in self.stopped.append(job.id) }
                }
            }
        }
    }

    private func job(_ id: String) -> MediaJob { MediaJob(id: id, words: id, recipe: MediaRecipe(model: "m")) }

    private func settle(_ isDone: () -> Bool) async {
        for _ in 0..<200 where !isDone() { try? await Task.sleep(for: .milliseconds(5)) }
    }

    @Test func oneIsMadeAtATimeAndTheNextStartsByItself() async {
        let maker = Maker()
        let runner = MediaRunner { maker.make($0) }
        runner.ask(job("a"))
        runner.ask(job("b"))
        #expect(runner.queue["a"]?.state == .working)
        #expect(runner.queue["b"]?.state == .waiting)
        maker.feeds["a"]?.yield(.sketch(Data([1]), index: 0, of: 2))
        maker.feeds["a"]?.yield(.made(["a0", "a1"]))
        await settle { runner.queue["b"]?.state == .working }
        #expect(runner.queue["a"]?.state == .done)
        #expect(runner.queue["a"]?.results == ["a0", "a1"])
        #expect(runner.queue["b"]?.state == .working)
    }

    @Test func whatAStoppedOneSaysIsNotHeard() async {
        let maker = Maker()
        let runner = MediaRunner { maker.make($0) }
        runner.ask(job("a"))
        let feed = maker.feeds["a"]
        runner.stop("a")
        feed?.yield(.made(["late"]))
        await settle { !maker.stopped.isEmpty }
        #expect(maker.stopped == ["a"])
        #expect(runner.queue["a"]?.state == .stopped)
        #expect(runner.queue["a"]?.results == [])
    }

    @Test func aRefusalSaysWhetherItIsWorthAskingAgain() async {
        let maker = Maker()
        let runner = MediaRunner { maker.make($0) }
        runner.ask(job("a"))
        maker.feeds["a"]?.finish(throwing: MediaRefusal("no", canRetry: false))
        await settle { runner.queue["a"]?.isOver == true }
        #expect(runner.queue["a"]?.state == .failed("no", canRetry: false))
        let isAsked = runner.retry("a")
        #expect(!isAsked)
    }

    @Test func aMakerThatGoesQuietHasFailed() async {
        let maker = Maker()
        let runner = MediaRunner { maker.make($0) }
        runner.ask(job("a"))
        maker.feeds["a"]?.finish()
        await settle { runner.queue["a"]?.isOver == true }
        #expect(runner.queue["a"]?.state == .failed("", canRetry: true))
        let isAsked = runner.retry("a")
        #expect(isAsked)
        #expect(runner.queue["a"]?.state == .working)
    }

    @Test func stoppingEverythingStartsNothing() async {
        let maker = Maker()
        let runner = MediaRunner { maker.make($0) }
        for id in ["a", "b", "c"] { runner.ask(job(id)) }
        runner.stopAll()
        #expect(runner.queue.open.isEmpty)
        #expect(maker.feeds.keys.sorted() == ["a"])
    }
}
