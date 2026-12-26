import MidgarCommerce
import MidgarCore
import MidgarOffers
import MidgarOffersUI
import MidgarStage
import MidgarUI
import Observation
import StoreKit
import SwiftUI

/// Runs the purchase sheet for a product with the options the store asks for. The view supplies it from the `\.purchase` environment action, a test from `Product.purchase(options:)`.
typealias MidgarPurchaseExecutor = @MainActor (Product, Set<Product.PurchaseOption>) async throws -> Product.PurchaseResult

/// The state behind a plan paywall: the plans StoreKit reports, the selected one, the purchase and restore in flight, and the toast and alert for outcomes.
///
/// A purchase goes through ``MidgarStore/purchase(_:showing:)``: the store gives it the Midgar ID as `appAccountToken`, and verification, the report queue, finish, the signals and the entitlements are the same as for ``MidgarStore/purchase(_:)``.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
@MainActor @Observable
final class MidgarPlanPaywallModel {
    enum Phase: Equatable {
        case loading
        case ready
        case unavailable
    }

    let configuration: MidgarPlanPaywallConfiguration
    private(set) var phase = Phase.loading
    private(set) var catalog = MidgarPlanCatalog.empty
    private(set) var selection = MidgarPlanSelection()
    private(set) var isPurchasing = false
    private(set) var isRestoring = false
    var toast: MidgarToast?
    var failureMessage: String?
    var isPresentingOfferCodeSheet = false
    private(set) var successCount = 0
    private(set) var failureCount = 0
    /// A purchase made on another device has unlocked this paywall (``watchForPurchaseElsewhere()``).
    private(set) var purchaseArrivedElsewhere = false

    /// The offer on the plans right now, or nil when they cost what they always do.
    private(set) var offer: MidgarOffer?

    @ObservationIgnored let store: MidgarStore
    @ObservationIgnored private let offers: MidgarOffers?
    @ObservationIgnored private let trialPolicy: MidgarTrialPolicy
    @ObservationIgnored private let loadProduct: @Sendable (String) async throws -> Product?
    @ObservationIgnored private let onEvent: @MainActor (MidgarPaywallEvent) -> Void
    @ObservationIgnored private var entitlementsBeforeRedemption = 0

    init(
        configuration: MidgarPlanPaywallConfiguration,
        store: MidgarStore,
        trialPolicy: MidgarTrialPolicy,
        offers: MidgarOffers? = .shared,
        loadProduct: @escaping @Sendable (String) async throws -> Product? = { id in try await Product.products(for: [id]).first },
        onEvent: @escaping @MainActor (MidgarPaywallEvent) -> Void
    ) {
        self.configuration = configuration
        self.store = store
        self.trialPolicy = trialPolicy
        self.offers = offers
        self.loadProduct = loadProduct
        self.onEvent = onEvent
    }

    var selectedID: String? {
        selection.selectedID
    }

    var selectedPlan: MidgarPlan? {
        catalog.plan(id: selectedID)
    }

    var isBusy: Bool {
        isPurchasing || isRestoring
    }

    /// Reads the plans, their prices and the offers StoreKit gives this customer. The selection survives a reload when its plan is still sold.
    func load() async {
        if catalog.plans.isEmpty {
            phase = .loading
        }
        do {
            let current = offers?.offer(at: .paywall)
            let planOffer = MidgarPlanOffer(current, among: configuration.productIDs)
            let productIDs = configuration.productIDs + (planOffer.map { [$0.productID] } ?? [])
            let products = try await store.products(productIDs)
            let terms = try await trialPolicy.terms(for: productIDs)
            let presentations = try await trialPolicy.presentations(for: productIDs)
            apply(MidgarPlanCatalog.make(
                products: products,
                terms: terms,
                presentations: presentations,
                order: configuration.productIDs,
                featuredID: configuration.featuredProductID,
                names: configuration.planNames,
                oneTimeNote: configuration.oneTimeNote,
                offer: planOffer
            ))
            show(planOffer == nil ? nil : current)
        } catch {
            MidgarLog.info("paywall: could not load plans: \(error)", category: .commerce)
            apply(.empty)
        }
    }

    /// Says that the offer is on screen, once its plan is.
    private func show(_ current: MidgarOffer?) {
        offer = current.flatMap { catalog.plan(id: $0.deal.product) == nil ? nil : $0 }
        if let offer {
            offers?.didShow(offer, at: .paywall)
        }
    }

    /// Keeps the plans at what they cost while the paywall is up: an offer that starts or stops meanwhile changes them, but never under a purchase that is running.
    func followOffers() async {
        guard let offers else {
            return
        }
        for await _ in offers.changes() {
            while isBusy {
                try? await Task.sleep(for: .milliseconds(300))
            }
            let current = offers.offer(at: .paywall)
            if current != offer, successCount == 0, MidgarPlanOffer(current, among: configuration.productIDs) != MidgarPlanOffer(offer, among: configuration.productIDs) {
                await load()
            }
        }
    }

    func select(_ id: String) {
        selection.select(id, in: catalog, isBusy: isBusy)
    }

    /// Chooses the plan `id` and buys it, for a paywall whose plans are its purchase buttons.
    func purchase(_ id: String, using execute: MidgarPurchaseExecutor) async {
        guard !isBusy else {
            return
        }
        select(id)
        guard selectedID == id else {
            return
        }
        await purchase(using: execute)
    }

    /// Buys the selected plan with the sheet `execute` shows.
    func purchase(using execute: MidgarPurchaseExecutor) async {
        guard let plan = selectedPlan, !isBusy else {
            return
        }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            let outcome = try await store.purchase(plan.id) { options in
                guard let product = try await loadProduct(plan.id) else {
                    throw MidgarStoreError.unknownProduct(plan.id)
                }
                return try await execute(product, options)
            }
            receive(MidgarPaywallEvent.event(for: .success(outcome), productID: plan.id))
        } catch {
            receive(MidgarPaywallEvent.event(for: .failure(error), productID: plan.id))
        }
    }

    /// Asks the store to restore, then reports whether the customer has anything.
    func restore() async {
        guard !isBusy else {
            return
        }
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await store.restore()
            receive(await hasPurchasesAfterRestore() ? .restored : .nothingToRestore)
        } catch {
            receive(.restoreFailed(message: MidgarCommerceUIStrings.restoreFailed))
        }
    }

    private func hasPurchasesAfterRestore() async -> Bool {
        if await !store.entitlements.isEmpty {
            return true
        }
        return await configuration.ownsPurchaseOutsideStore?() ?? false
    }

    /// While a paywall that offers ``MidgarPhoneHandoff`` is up, asks the store on ``MidgarPhoneHandoffSchedule`` and listens to it. When one of this paywall's products arrives from another device, the hero celebrates, the handoff panel turns into its `arrived` line and the app hears ``MidgarPaywallEvent/restored``, once. A purchase or restore this paywall runs reports itself, and nothing is watched for a customer who already owns a plan. Ends when the paywall goes.
    func watchForPurchaseElsewhere() async {
        guard configuration.phoneHandoff != nil, await !ownsAPlan() else {
            return
        }
        let events = await store.events()
        let poll = Task { [store] in await MidgarPhoneHandoffSchedule.watch(store) }
        defer { poll.cancel() }
        for await _ in events {
            guard successCount == 0, !isBusy, await ownsAPlan() else {
                continue
            }
            MidgarLog.info("paywall: a purchase arrived from another device", category: .commerce)
            successCount += 1
            purchaseArrivedElsewhere = true
            try? await Task.sleep(for: max(MidgarHero.celebrationWorthWatching ?? .zero, Self.arrivalHold))
            onEvent(.restored)
            return
        }
    }

    /// How long the unlocked paywall stays up before the app closes it. The customer was looking at the phone in
    /// their hand, so the television says it heard the purchase for long enough to be seen when they look up.
    static let arrivalHold = Duration.seconds(2.5)

    private func ownsAPlan() async -> Bool {
        let unlocks = Set(configuration.productIDs.compactMap { store.unlock(of: $0) })
        return await store.entitlements.contains { configuration.productIDs.contains($0.productID) || unlocks.contains($0.name) }
    }

    /// Opens the offer code sheet.
    func redeemCode() {
        guard !isBusy else {
            return
        }
        isPresentingOfferCodeSheet = true
        Task { entitlementsBeforeRedemption = await store.entitlements.count }
    }

    /// The sheet reports nothing about the code, so a redemption shows only as the store's entitlements growing a moment after the sheet is gone. Reports ``MidgarPaywallEvent/redeemed`` when they did.
    func offerCodeSheetFinished(_ result: Result<Void, any Error>) async {
        guard case .success = result else {
            MidgarLog.info("paywall: the offer code sheet failed", category: .commerce)
            return
        }
        for _ in 0..<Self.redemptionPollAttempts {
            if await store.entitlements.count > entitlementsBeforeRedemption {
                receive(.redeemed)
                return
            }
            try? await Task.sleep(for: Self.redemptionPollInterval)
        }
    }

    private static let redemptionPollAttempts = 8
    private static let redemptionPollInterval = Duration.milliseconds(500)

    /// Shows the outcome, tells the app, and reads the plans again after anything that can change offer eligibility.
    func receive(_ event: MidgarPaywallEvent) {
        switch event {
        case .purchased, .cancelled:
            break
        case .pending:
            toast = MidgarToast(MidgarCommerceUIStrings.purchasePending, style: .info, duration: 5)
        case .restored:
            toast = .success(MidgarCommerceUIStrings.purchasesRestored)
        case .nothingToRestore:
            toast = MidgarToast(MidgarCommerceUIStrings.nothingToRestore, style: .info)
        case .failed(let message), .restoreFailed(let message):
            failureMessage = message
        case .redeemed:
            break
        }
        countFeedback(for: event)
        tell(event)
        if event.isSuccess {
            Task { await load() }
        }
    }

    /// Tells the app. A success with something to see is told once it has been seen, since the app closes the
    /// paywall on it.
    private func tell(_ event: MidgarPaywallEvent) {
        guard event.isSuccess, let hold = successHold else {
            onEvent(event)
            return
        }
        Task {
            try? await Task.sleep(for: hold)
            onEvent(event)
        }
    }

    /// How long a success is watched before the app hears of it: the line of thanks over a television's picture, or
    /// a stage hero's celebration.
    private var successHold: Duration? {
        if configuration.isTelevisionScene {
            return Self.arrivalHold
        }
        guard case .stage = configuration.hero.artwork else {
            return nil
        }
        return MidgarHero.celebrationWorthWatching
    }

    private func countFeedback(for event: MidgarPaywallEvent) {
        switch event {
        case .purchased, .restored, .redeemed:
            successCount += 1
        case .failed, .restoreFailed:
            failureCount += 1
        case .pending, .cancelled, .nothingToRestore:
            break
        }
    }

    private func apply(_ catalog: MidgarPlanCatalog) {
        self.catalog = catalog
        phase = catalog.plans.isEmpty ? .unavailable : .ready
        selection.reconcile(with: catalog)
    }
}
