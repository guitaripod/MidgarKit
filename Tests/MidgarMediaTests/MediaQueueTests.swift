import Foundation
import Testing

@testable import MidgarMedia

@Suite struct MediaQueueTests {
    private func job(_ id: String) -> MediaJob { MediaJob(id: id, words: id, recipe: MediaRecipe(model: "m")) }

    private func queue(_ ids: String..., limit: Int = 1) -> MediaQueue {
        var queue = MediaQueue(limit: limit)
        for id in ids { queue.add(job(id)) }
        return queue
    }

    @Test func oneIsMadeAtATimeInTheOrderAsked() {
        var queue = queue("a", "b", "c")
        #expect(queue.start()?.id == "a" && queue.start() == nil)
        queue.finish("a", results: ["1.png"])
        #expect(queue.start()?.id == "b")
        #expect(queue["a"]?.state == .done && queue["a"]?.results == ["1.png"])
    }

    @Test func onlySoManyWaitAndNoneTwice() {
        var queue = MediaQueue(depth: 2)
        #expect(queue.add(job("a")) && !queue.add(job("a")) && queue.add(job("b")) && !queue.add(job("c")))
        _ = queue.start()
        let hasTaken = queue.add(job("c"))
        #expect(hasTaken)
    }

    @Test func aStoppedJobTakesNoMoreNews() {
        var queue = queue("a")
        _ = queue.start()
        queue.stop("a")
        queue.sketched("a", 0, of: 2)
        queue.finish("a", results: ["late.png"])
        #expect(queue["a"]?.state == .stopped && queue["a"]?.results.isEmpty == true && queue["a"]?.step == 0)
    }

    @Test func aFailedOneGoesToTheBackWhenAskedForAgain() {
        var queue = queue("a", "b")
        _ = queue.start()
        queue.fail("a", "no network")
        let isBack = queue.retry("a")
        #expect(isBack)
        #expect(queue.jobs.map(\.id) == ["b", "a"] && queue["a"]?.state == .waiting)
        _ = queue.start()
        queue.fail("b", "refused", canRetry: false)
        let isRefused = !queue.retry("b")
        #expect(isRefused)
    }

    @Test func whatIsPutAwayComesBackWhereItWas() {
        var queue = queue("a", "b", "c")
        queue.stop("b")
        queue.putAway("a")
        #expect(queue.jobs.count == 3)
        queue.putAway("b")
        #expect(queue.jobs.map(\.id) == ["a", "c"] && queue.canBringBack)
        #expect(queue.bringBack()?.id == "b" && queue.jobs.map(\.id) == ["a", "b", "c"] && !queue.canBringBack)
    }

    @Test func progressIsOnlySaidOnceSomethingWasSeenAndIsNeverDoneBeforeItIs() {
        var queue = queue("a")
        _ = queue.start()
        #expect(queue["a"]?.progress == nil)
        for step in 0..<5 {
            queue.sketched("a", step, of: 3)
            #expect(queue["a"]!.progress! < 1)
        }
    }

    /// Whatever is done to it in whatever order, no more run than may, and nobody is lost or doubled.
    @Test func noOrderOfEventsBreaksIt() {
        var dice = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            var queue = MediaQueue(limit: Int.random(in: 1...3, using: &dice), depth: 4)
            var made = 0
            for _ in 0..<120 {
                let someone = queue.jobs.randomElement(using: &dice)?.id ?? ""
                switch Int.random(in: 0..<9, using: &dice) {
                case 0, 1:
                    made += 1
                    queue.add(job("\(made)"))
                case 2: _ = queue.start()
                case 3: queue.finish(someone, results: [someone])
                case 4: queue.fail(someone, "x", canRetry: .random(using: &dice))
                case 5: queue.stop(someone)
                case 6: queue.retry(someone)
                case 7: queue.putAway(someone)
                default: queue.bringBack()
                }
                #expect(queue.working.count <= queue.limit && queue.waiting.count <= queue.depth + 1)
                #expect(Set(queue.jobs.map(\.id)).count == queue.jobs.count)
            }
        }
    }
}
