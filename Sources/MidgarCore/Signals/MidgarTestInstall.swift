import Foundation

/// This process's answer to whether it is a test install (see ``MidgarSignalsInstallSource/isTestInstall(bundle:fileManager:)``), asked once and shared by usage counts and every request to the gateway.
package actor MidgarTestInstall {
    package static let shared = MidgarTestInstall(ask: { await MidgarSignalsInstallSource.isTestInstall() })

    private let ask: @Sendable () async -> Bool
    private var asking: Task<Bool, Never>?
    private var answer: Bool?

    init(ask: @escaping @Sendable () async -> Bool) {
        self.ask = ask
    }

    /// Waits for the answer, asking StoreKit the first time.
    package func isTest() async -> Bool {
        if let answer {
            return answer
        }
        let task = asking ?? Task { await ask() }
        asking = task
        let value = await task.value
        answer = value
        return value
    }

    /// The answer if it is already known, without waiting: nil the first time, which also starts the asking, so a request never waits on StoreKit.
    func knownAnswer() -> Bool? {
        if answer == nil, asking == nil {
            let task = Task { await ask() }
            asking = task
            Task { await self.settle(with: task) }
        }
        return answer
    }

    private func settle(with task: Task<Bool, Never>) async {
        let value = await task.value
        answer = value
    }
}
