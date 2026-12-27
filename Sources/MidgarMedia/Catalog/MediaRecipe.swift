import Foundation

/// How something is to be made: a model and what its controls are set to. What nobody touched is not in it, so a
/// better default reaches people without their settings being rewritten.
public struct MediaRecipe: Sendable, Equatable, Codable {
    public var model: String
    public private(set) var choices: [String: MediaValue]

    public init(model: String, choices: [String: MediaValue] = [:]) {
        self.model = model
        self.choices = choices
    }

    /// What `control` is set to.
    public func value(of control: MediaControl) -> MediaValue {
        choices[control.id].flatMap(control.accepts) ?? control.standard
    }

    /// Sets one thing, and moves whatever it rules out to the first answer that is still open.
    public mutating func set(_ control: MediaControl, to value: MediaValue, in model: MediaModel) {
        guard let taken = control.accepts(value) else { return }
        choices[control.id] = taken == control.standard ? nil : taken
        for (id, open) in control.option(taken)?.narrows ?? [:] {
            guard let other = model.control(id), !open.contains(self.value(of: other)) else { continue }
            guard let first = open.first(where: { other.accepts($0) != nil }) else { continue }
            choices[id] = first == other.standard ? nil : first
        }
    }

    public mutating func reset() { choices = [:] }

    /// The answers still open for `control`, with what the other choices rule out left away.
    public func open(_ control: MediaControl, in model: MediaModel) -> [MediaOption] {
        let limits = model.controls.filter { $0.id != control.id }
            .compactMap { $0.option(value(of: $0))?.narrows?[control.id] }
        return control.options.filter { option in limits.allSatisfy { $0.contains(option.value) } }
    }

    /// The same wishes for another model, as far as it has the controls for them.
    public func settled(for model: MediaModel) -> MediaRecipe {
        var next = MediaRecipe(model: model.id)
        for control in model.controls where control.kind != .region {
            guard let wish = choices[control.id], control.accepts(wish) != nil else { continue }
            next.set(control, to: wish, in: model)
        }
        return next
    }

    /// Whether everything is as it comes.
    public func isStandard(in model: MediaModel) -> Bool { changed(in: model).isEmpty }

    /// The controls that somebody has set to something else.
    public func changed(in model: MediaModel) -> [MediaControl] {
        model.controls.filter { $0.kind != .region && value(of: $0) != $0.standard }
    }

    /// What it costs, in the units the model's price is in.
    public func price(in model: MediaModel) -> Int {
        let times = model.controls.compactMap { $0.option(value(of: $0))?.price }.reduce(1, *)
        return Int((Double(model.price) * times).rounded(.up))
    }

    /// What it would cost with one thing set to something else, and with whatever that moves.
    public func price(in model: MediaModel, with control: MediaControl, at value: MediaValue) -> Int {
        var other = self
        other.set(control, to: value, in: model)
        return other.price(in: model)
    }

    /// Height over width of what will come out, where that is known before it does.
    public func ratio(in model: MediaModel) -> Double? {
        model.controls.lazy.compactMap { $0.option(value(of: $0))?.ratio }.first
    }

    /// The fields a request carries for it, for a service that reads them by the names the model declared. What is as it
    /// comes is left out, and so is what only means something with a picture when there is none.
    public func fields(in model: MediaModel, hasReference: Bool) -> [String: MediaValue] {
        var fields: [String: MediaValue] = [:]
        for control in changed(in: model) where hasReference || !control.needsReference {
            fields[control.wire] = value(of: control)
        }
        return fields
    }
}
