import Foundation
import MidgarOffers

/// What the inspector writes, the same on every platform.
enum MidgarOffersInspectorText {
    static func document(_ standing: (version: Int?, heardAt: Date?)) -> String {
        let version = standing.version.map { "Version \($0)" } ?? "None"
        let heard = standing.heardAt.map { "heard \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "never heard from the service"
        return "\(version), \(heard)"
    }

    static func headline(_ report: MidgarOfferReport) -> String {
        "\(report.id)\(report.isDraft ? " (draft)" : ""): \(report.verdict)"
    }

    static func lines(_ report: MidgarOfferReport) -> String {
        [
            report.title,
            report.price.map { price in report.regular.map { "\(price) instead of \($0)" } ?? price },
            "Shows on \(report.places.isEmpty ? "nothing" : report.places.joined(separator: ", ")), asked for \(report.asked.joined(separator: ", "))",
            report.asked.contains("ribbon") ? "Ribbon \(report.ribbon)" : nil
        ].compactMap { $0 }.joined(separator: "\n")
    }
}
