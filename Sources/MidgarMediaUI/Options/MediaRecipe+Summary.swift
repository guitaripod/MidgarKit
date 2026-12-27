import MidgarMedia

extension MediaRecipe {
    /// What somebody has set to something else, on one line to read and in whole words to hear, or nil while everything is
    /// as it comes. The model is not in it: an app names that where it says what the picture costs.
    public func summary(in model: MediaModel, hasReference: Bool) -> (text: String, spoken: String)? {
        let set = changed(in: model).filter { hasReference || !$0.needsReference }
        guard !set.isEmpty else { return nil }
        let text = set.map { short($0) }.joined(separator: " \u{B7} ")
        let spoken = set.map { control in
            let name = MediaWords.control(control)
            guard let option = control.option(value(of: control)) else { return name }
            return "\(name): \(MediaWords.spoken(option, of: control))"
        }.joined(separator: ", ")
        return (text, spoken)
    }

    /// A number says nothing without its name, and how many has a sign of its own.
    private func short(_ control: MediaControl) -> String {
        let value = value(of: control)
        if control.meaning == .count, let number = value.number { return "\u{D7}\(number.formatted())" }
        guard let option = control.option(value) else {
            return value.number.map { "\(MediaWords.control(control)) \($0.formatted())" } ?? MediaWords.control(control)
        }
        guard case .word = value else { return MediaWords.control(control) }
        return MediaWords.option(option, of: control)
    }
}
