import CoreImage
import CoreImage.CIFilterBuiltins
import MidgarCommerce
import MidgarUI
import SwiftUI

/// A second way to buy from a television: a code the customer scans with their iPhone, which opens the purchase on the phone, where Face ID confirms it in one press instead of a password typed with a remote. The App Store syncs the purchase to every device of the Apple Account, and the paywall watches for it (``MidgarStore/refreshOnDevice()``), so the television unlocks by itself: the hero celebrates, the code gives way to `arrived` and the app hears ``MidgarPaywallEvent/restored``, the outcome of a store that found the customer's purchase. The app passes the words, already localized, and an address that opens its own paywall on the phone or its App Store page where the app is not installed.
///
/// Only tvOS draws it, in the pitch column beside the plans; other platforms ignore it.
public struct MidgarPhoneHandoff: Sendable, Equatable {
    public let url: URL
    public let title: String
    public let detail: String
    public let arrived: String

    public init(url: URL, title: String, detail: String, arrived: String) {
        self.url = url
        self.title = title
        self.detail = detail
        self.arrived = arrived
    }
}

/// How often a paywall that offers ``MidgarPhoneHandoff`` asks the store whether the purchase has arrived: StoreKit on this device every few seconds, because that read is local, and the full refresh with the ledger now and then. It stops after twenty minutes, long past any purchase someone is making on the phone in their hand.
enum MidgarPhoneHandoffSchedule {
    enum Step: Equatable {
        case onDevice
        case full
    }

    static let interval: Duration = .seconds(3)
    static let stepsPerFullRefresh = 10
    static let lifetime: Duration = .seconds(20 * 60)

    /// The read to make at `step`, counted from zero after the first wait, or nil once the watch has run its course.
    static func step(_ step: Int) -> Step? {
        guard interval * (step + 1) <= lifetime else {
            return nil
        }
        return (step + 1).isMultiple(of: stepsPerFullRefresh) ? .full : .onDevice
    }

    /// Asks `store` on the schedule until the task is cancelled or the schedule ends.
    static func watch(_ store: MidgarStore, sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) async {
        var count = 0
        while let next = step(count) {
            do {
                try await sleep(interval)
            } catch {
                return
            }
            switch next {
            case .onDevice:
                await store.refreshOnDevice()
            case .full:
                await store.refresh()
            }
            count += 1
        }
    }
}

/// The code to scan and what it does, on a white plate so any camera reads it from the sofa. When the purchase arrives the panel says so in place, where the viewer looks when they glance up from the phone, at the same size so nothing beside it moves.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarPhoneHandoffPanel: View {
    let handoff: MidgarPhoneHandoff
    var hasArrived = false

    @Environment(\.midgarTheme) private var theme

    static let codeSide: CGFloat = 180

    var body: some View {
        HStack(alignment: .center, spacing: theme.spacing.xl) {
            ZStack {
                code.opacity(hasArrived ? 0 : 1)
                seal.opacity(hasArrived ? 1 : 0)
            }
            ZStack(alignment: .leading) {
                VStack(alignment: .leading, spacing: theme.spacing.s) {
                    Label {
                        Text(verbatim: handoff.title)
                            .midgarFont(.headline)
                            .foregroundStyle(theme.label.color)
                    } icon: {
                        Image(systemName: "iphone.gen3")
                            .foregroundStyle(theme.accent.color)
                    }
                    Text(verbatim: handoff.detail)
                        .midgarFont(.subheadline)
                        .foregroundStyle(theme.secondaryLabel.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .opacity(hasArrived ? 0 : 1)
                Text(verbatim: handoff.arrived)
                    .midgarFont(.title2)
                    .foregroundStyle(theme.label.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(hasArrived ? 1 : 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(.easeInOut(duration: 0.4), value: hasArrived)
        .padding(theme.spacing.l)
        .background {
            RoundedRectangle(cornerRadius: theme.radius.card, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay {
                    RoundedRectangle(cornerRadius: theme.radius.card, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                }
        }
        .accessibilityElement(children: .combine)
        .onChange(of: hasArrived) { _, arrived in
            if arrived {
                AccessibilityNotification.Announcement(handoff.arrived).post()
            }
        }
    }

    private var seal: some View {
        Image(systemName: "checkmark.seal.fill")
            .resizable()
            .scaledToFit()
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, Color.green)
            .padding(Self.codeSide * 0.18)
            .frame(width: Self.codeSide, height: Self.codeSide)
            .padding(theme.spacing.m)
            .background(RoundedRectangle(cornerRadius: theme.radius.medium, style: .continuous).fill(Color.white.opacity(0.08)))
    }

    @ViewBuilder
    private var code: some View {
        if let image = Self.code(for: handoff.url) {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .frame(width: Self.codeSide, height: Self.codeSide)
                .padding(theme.spacing.m)
                .background(RoundedRectangle(cornerRadius: theme.radius.medium, style: .continuous).fill(.white))
        }
    }

    /// The address as a QR code with medium error correction, one pixel a module, which the view scales up without smoothing so the edges stay sharp.
    static func code(for url: URL) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else {
            return nil
        }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
