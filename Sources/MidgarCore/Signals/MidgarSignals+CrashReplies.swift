import Foundation

extension MidgarSignals {
    /// Tells the person about the crashes and freezes their device reported, when there is news: that a report arrived, that this version fixes it, or that an update does. It runs at launch and on every return to the foreground, and costs nothing while no report is open: the server is asked at most once a day and only while a reported fault is not known fixed, the App Store at most once a day and only while a fix is out of reach of the version the person runs. Nothing is asked or shown while no presenter is installed, usage counts are off, signals are killed, or this is not an App Store install.
    public func offerCrashReply() async {
        guard !hasNoCrashReports, let present = crashReplyPresenter(), !isOfferingCrashReply, hasAdopted, consent.isEnabled else {
            return
        }
        isOfferingCrashReply = true
        defer { isOfferingCrashReply = false }
        await resolveInstallSource()
        guard !isSuppressed else {
            return
        }
        guard let reply = await nextCrashReply(), !isSuppressed, await present(reply) else {
            return
        }
        changeDiagnostics { $0.reported = MidgarCrashReplies.told(reply, in: $0.reported) }
    }

    /// The reply to show now, if any, keeping what the server and the App Store answered on disk. Counts turned off while either is asked leave the emptied file empty.
    func nextCrashReply() async -> MidgarCrashReply? {
        let today = Self.dayKey(now())
        changeDiagnostics { $0.reported = MidgarCrashReplies.pruned($0.reported, today: today) }
        let reported = diagnosticsStore.load().reported
        guard !reported.isEmpty else {
            hasNoCrashReports = true
            return nil
        }
        if let received = MidgarCrashReplies.receivedReply(reported) {
            return received
        }
        await learnFixes(today: today)
        guard !isSuppressed else {
            return nil
        }
        return await fixReply(today: today)
    }

    /// Asks the server which open faults are fixed, once a day, and keeps the answer.
    private func learnFixes(today: String) async {
        let state = diagnosticsStore.load()
        let open = MidgarCrashReplies.unresolved(state.reported)
        guard !open.isEmpty, state.fixesAsked != today, let fixed = await fetchFixes(open.map(\.fingerprint)) else {
            return
        }
        changeDiagnostics { state in
            state.fixesAsked = today
            state.reported = MidgarCrashReplies.applying(fixed, to: state.reported)
        }
    }

    /// The fix reply for the fault this version fixes, or for one an update on the App Store fixes; the App Store is asked once a day.
    private func fixReply(today: String) async -> MidgarCrashReply? {
        let state = diagnosticsStore.load()
        guard let fault = MidgarCrashReplies.fixedFault(state.reported, running: currentAppVersion), let version = fault.fixedIn else {
            return nil
        }
        let fingerprints = MidgarCrashReplies.fixedBy(version, in: state.reported)
        if let running = currentAppVersion, MidgarCrashReplies.compare(running, version) != .orderedAscending {
            return MidgarCrashReply(fault: fault.fault, news: .fixedHere(version: version), fingerprints: fingerprints)
        }
        guard state.storeAsked != today else {
            return nil
        }
        changeDiagnostics { $0.storeAsked = today }
        guard let listing = await appStore.listing(), MidgarCrashReplies.compare(listing.version, version) != .orderedAscending else {
            return nil
        }
        return MidgarCrashReply(fault: fault.fault, news: .fixedInUpdate(version: version, storeURL: listing.page), fingerprints: fingerprints)
    }
}
