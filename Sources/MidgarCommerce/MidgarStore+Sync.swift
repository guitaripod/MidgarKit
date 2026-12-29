import Foundation
import MidgarCore

extension MidgarStore {
    /// Brings everything up to date: StoreKit's current entitlements, the queued reports, the ledger's answer. Call it whenever a screen needs fresh entitlements; at launch and when the app returns to the foreground the store catches up by itself (``catchUp()``). Calls that overlap share one run, and a call that arrives mid-run makes it run once more so nothing it saw is stale.
    public func refresh() async {
        await refresh(asksLedger: true, reportingLedgerFailure: true)
    }

    /// How long the ledger's answer stands for a run nobody asked for.
    static let ledgerAnswerLifetime: TimeInterval = 5 * 60

    /// The run the store makes by itself, at launch and at every return to the foreground, which on a Mac is every click into the app. It reads this device again and asks the ledger only when that can tell something new: when its answer is older than ``ledgerAnswerLifetime``, a report reached it, or StoreKit's list changed.
    func catchUp() async {
        await refresh(asksLedger: false, reportingLedgerFailure: true)
    }

    /// The one run every refresh and the background retry share, so overlapping calls still do one pass. A caller that `asksLedger` gets an answer given after its call: a request the running pass has yet to send serves it too, and only one that had already left is sent once more. A refresh the app asked for reports a ledger it could not reach; the retry already knows the ledger is unavailable and must not report that same failure on every attempt.
    private func refresh(asksLedger: Bool, reportingLedgerFailure: Bool) async {
        if asksLedger {
            ledgerWanted = true
        }
        if let running = syncTask {
            rerunRequested = true
            await running.value
            return
        }
        let task = Task { await self.performRefresh(reportingLedgerFailure: reportingLedgerFailure) }
        syncTask = task
        await task.value
    }

    /// Re-reads StoreKit's current entitlements on this device and tells observers when they changed, without asking the ledger or sending the queue. Cheap enough to call every few seconds while a screen waits for a purchase made on another device, such as a television's paywall waiting for the customer's iPhone: StoreKit lists that purchase here once the App Store has synced it, sometimes before its updates listener delivers it. Call ``refresh()`` for the full run.
    public func refreshOnDevice() async {
        await refreshLocal()
        publishIfChanged()
    }

    private func performRefresh(reportingLedgerFailure: Bool) async {
        repeat {
            rerunRequested = false
            let listed = hasReadStoreKit ? localEntitlements : nil
            await refreshLocal()
            let hasReported = await flushReports()
            if hasReported || listed.map({ $0 != localEntitlements }) ?? false {
                ledgerWanted = true
            }
            await refreshLedger(reportingFailure: reportingLedgerFailure)
            publishIfChanged()
            await noteContext()
            tellOffers(.changed)
        } while rerunRequested
        syncTask = nil
        ensureRetryLoop()
    }

    /// Queues a signed transaction for the ledger and writes the queue to disk. A newer version of a queued transaction (a refund) replaces the older one.
    func enqueueReport(_ transaction: StoreTransaction) {
        state.pending.removeAll { $0.transactionID == transaction.id }
        state.pending.append(PendingReport(
            transactionID: transaction.id,
            productID: transaction.productID,
            signedTransaction: transaction.jws,
            queuedAt: clock()
        ))
        persist()
    }

    /// Sends the queue in order and says whether the ledger took any of it. A report leaves the queue when the ledger acknowledges it or refuses it for good; any other failure stops the run and leaves the rest for the retry.
    func flushReports() async -> Bool {
        var hasReported = false
        for report in state.pending {
            do {
                try await ledger.report(signedTransaction: report.signedTransaction)
                removeReport(report)
                hasReported = true
            } catch {
                if Self.isPermanentRefusal(error) {
                    log("commerce: the ledger refused the transaction of \(report.productID) (\(error.serverCode ?? "no code")), dropping it")
                    removeReport(report)
                } else {
                    log("commerce: the ledger report of \(report.productID) will be retried (\(Self.describe(error)))")
                    return hasReported
                }
            }
        }
        return hasReported
    }

    /// The ledger will never accept these: the transaction belongs to another Midgar ID or app, does not verify, or is malformed. Everything else (offline, 5xx, rate limits, a missing token, an unexpected 4xx while the ledger is not deployed yet) is retried.
    static func isPermanentRefusal(_ error: MidgarHTTPError) -> Bool {
        guard case .server(let status, let code, _) = error, status == 400 || status == 403, let code else {
            return false
        }
        return ["account_mismatch", "bundle_mismatch", "unverifiable_payload", "invalid_request"].contains(code)
    }

    /// A short name for a failure, safe to log: never the server's message.
    static func describe(_ error: MidgarHTTPError) -> String {
        switch error {
        case .offline: return "offline"
        case .timeout: return "timeout"
        case .unauthorized: return "unauthorized"
        case .paymentRequired: return "paymentRequired"
        case .rateLimited: return "rateLimited"
        case .notFound: return "notFound"
        case .server(let status, _, _): return "http \(status)"
        case .decoding: return "decoding"
        case .invalidRequest: return "invalidRequest"
        case .cancelled: return "cancelled"
        case .tokenUnavailable: return "tokenUnavailable"
        }
    }

    private func removeReport(_ report: PendingReport) {
        state.pending.removeAll { $0 == report }
        persist()
    }

    func persist() {
        if !storage.save(state) {
            log("commerce: the commerce file could not be written, queued reports would be lost on relaunch")
        }
    }

    /// Fetches the ledger's entitlements for this Midgar ID and keeps them with the time, unless nobody wants a new answer (``ledgerWanted``) and the last one is recent. When the ledger cannot answer the last snapshot stays and the next run asks again whatever its age, and with `reportingFailure` the failure is counted as `error.hit` if the app stayed in front of the person while the request ran (``AppPresence``): one iOS cut off by suspending the app says nothing about the ledger. It is never friction (``MidgarFriction``): the app asks by itself at every return to the front, and someone who opens a music player offline has not had a purchase fail. A snapshot for another Midgar ID or another environment is discarded first, so it can never grant anything.
    func refreshLedger(reportingFailure: Bool) async {
        let current: String
        do {
            current = try await identity.midgarId.lowercased()
        } catch {
            log("commerce: ledger refresh skipped, the Midgar ID is unavailable")
            return
        }
        let sandbox = await ledgerUsesSandbox()
        let environment = sandbox ? "Sandbox" : "Production"
        if let snapshot = state.ledger, snapshot.midgarId != current || snapshot.environment != environment {
            log("commerce: the Midgar ID or environment changed, ledger cache cleared")
            state.ledger = nil
            persist()
        }
        guard ledgerWanted || !hasRecentLedgerAnswer else {
            return
        }
        ledgerWanted = false
        let mark = presence.mark()
        do {
            let response = try await ledger.entitlements(sandbox: sandbox)
            state.ledger = LedgerSnapshot(
                midgarId: response.midgarId.lowercased(),
                environment: environment,
                fetchedAt: clock(),
                entitlements: response.entitlements
            )
            persist()
        } catch {
            ledgerWanted = true
            log("commerce: the ledger entitlements are unavailable (\(Self.describe(error))), using the cache and StoreKit")
            if reportingFailure, presence.stayedInFront(since: mark) {
                MidgarStoreFault.report(error, domain: .restore, operation: "entitlement refresh failed", felt: false)
            }
        }
    }

    /// Whether the ledger answered within ``ledgerAnswerLifetime``. An answer from the future is of a clock that was set back, and counts for nothing.
    private var hasRecentLedgerAnswer: Bool {
        guard let snapshot = state.ledger else {
            return false
        }
        return (0..<Self.ledgerAnswerLifetime).contains(clock().timeIntervalSince(snapshot.fetchedAt))
    }

    /// Sandbox and Xcode builds read the ledger's Sandbox environment; production reads Production. The environment is what StoreKit says about this install (`AppTransaction.environment`) unless a transaction already showed a non-production one.
    func ledgerUsesSandbox() async -> Bool {
        if resolvedEnvironment == nil {
            resolvedEnvironment = await storeKit.appEnvironment()
        }
        return (resolvedEnvironment ?? .production) != .production
    }

    /// Starts the background retry when reports are waiting, and stops it when the queue is empty.
    func ensureRetryLoop() {
        guard !state.pending.isEmpty else {
            retryTask?.cancel()
            retryTask = nil
            return
        }
        guard retryTask == nil else {
            return
        }
        retryTask = Task { [weak self, sleep] in
            var attempt = 0
            while true {
                let delays = MidgarStore.retryDelays
                do {
                    try await sleep(.seconds(delays[min(attempt, delays.count - 1)]))
                } catch {
                    return
                }
                guard let store = self, await store.retryOnce() else {
                    return
                }
                attempt += 1
            }
        }
    }

    /// Runs a refresh and reports whether reports are still waiting. The ledger is asked once a report reached it.
    private func retryOnce() async -> Bool {
        await refresh(asksLedger: false, reportingLedgerFailure: false)
        return !state.pending.isEmpty
    }
}
