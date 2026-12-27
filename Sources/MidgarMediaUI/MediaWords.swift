import Foundation
import MidgarMedia

/// Every word the media module shows or says, from its own string catalog. What a model calls its own controls comes from
/// whoever serves it, and is only used where the kit has no word for it.
package enum MediaWords {
    static var regionTitle: String {
        String(localized: "What may change", bundle: .module, comment: "Title of the screen where someone paints over the part of a photo that the AI may change")
    }

    static var regionHint: String {
        String(localized: "Paint over what may change. The rest stays as it is.", bundle: .module, comment: "Instruction above a photo that someone paints on with a finger")
    }

    static var regionButton: String {
        String(localized: "Paint over it", bundle: .module, comment: "Button that opens the screen where someone paints over the part of a photo that may change")
    }

    static var paint: String {
        String(localized: "Paint", bundle: .module, comment: "Name of the brush tool, spoken by VoiceOver")
    }

    static var erase: String {
        String(localized: "Erase", bundle: .module, comment: "Name of the eraser tool, spoken by VoiceOver")
    }

    static var brushSize: String {
        String(localized: "Brush size", bundle: .module, comment: "Name of the slider that makes the brush thicker or thinner")
    }

    static var undo: String {
        String(localized: "Undo", bundle: .module, comment: "Button that takes back the last brush stroke")
    }

    static var done: String {
        String(localized: "Done", bundle: .module, comment: "Button that closes a screen and keeps what was set on it")
    }

    static var cancel: String {
        String(localized: "Cancel", bundle: .module, comment: "Button that closes a screen without keeping anything")
    }

    static var discardTitle: String {
        String(localized: "Discard what you painted?", bundle: .module, comment: "Question asked when someone leaves the painting screen with strokes on the photo")
    }

    static var discard: String {
        String(localized: "Discard", bundle: .module, comment: "Button that throws the painted strokes away")
    }

    static var keepPainting: String {
        String(localized: "Keep Painting", bundle: .module, comment: "Button that stays on the painting screen")
    }

    static var cellHint: String {
        String(localized: "Lets this part of the picture change", bundle: .module, comment: "VoiceOver hint of one ninth of a photo that can be switched on")
    }

    static func cell(_ index: Int) -> String {
        switch index {
        case 0: String(localized: "Top left", bundle: .module, comment: "One ninth of a photo")
        case 1: String(localized: "Top middle", bundle: .module, comment: "One ninth of a photo")
        case 2: String(localized: "Top right", bundle: .module, comment: "One ninth of a photo")
        case 3: String(localized: "Middle left", bundle: .module, comment: "One ninth of a photo")
        case 4: String(localized: "Middle", bundle: .module, comment: "The middle ninth of a photo")
        case 5: String(localized: "Middle right", bundle: .module, comment: "One ninth of a photo")
        case 6: String(localized: "Bottom left", bundle: .module, comment: "One ninth of a photo")
        case 7: String(localized: "Bottom middle", bundle: .module, comment: "One ninth of a photo")
        default: String(localized: "Bottom right", bundle: .module, comment: "One ninth of a photo")
        }
    }

    static var shelf: String {
        String(localized: "Pictures", bundle: .module, comment: "VoiceOver name of the strip of small pictures that were made")
    }

    static var stop: String {
        String(localized: "Stop", bundle: .module, comment: "Button that stops a picture that is being made or waits its turn")
    }

    static func state(_ state: MediaShelfItem.State) -> String? {
        switch state {
        case .waiting: String(localized: "Waiting", bundle: .module, comment: "State of a picture that waits for the one before it")
        case .working(let share?):
            share.formatted(.percent.precision(.fractionLength(0)))
        case .working(nil): String(localized: "Being made", bundle: .module, comment: "State of a picture the AI is working on")
        case .done: nil
        case .failed: String(localized: "Failed", bundle: .module, comment: "State of a picture that could not be made")
        case .stopped: String(localized: "Stopped", bundle: .module, comment: "State of a picture someone stopped")
        }
    }

    static var waitsItsTurn: String {
        String(localized: "Waiting its turn", bundle: .module, comment: "Shown for a picture that waits until the one before it is made")
    }

    static var setsOut: String {
        String(localized: "Getting started", bundle: .module, comment: "The AI has begun a picture and there is nothing to see yet")
    }

    static var takesShape: String {
        String(localized: "Taking shape", bundle: .module, comment: "The AI is making a picture and a first version of it can be seen")
    }

    static func setsOut(_ seconds: String) -> String { setsOut + " \u{B7} " + seconds }
    static func takesShape(_ seconds: String) -> String { takesShape + " \u{B7} " + seconds }

    static var original: String {
        String(localized: "Original", bundle: .module, comment: "Shown over the photo an edit started from, while a finger holds the picture")
    }

    static var showOriginal: String {
        String(localized: "Show Original", bundle: .module, comment: "VoiceOver action that shows the photo an edit started from for a moment")
    }

    static var options: String {
        String(localized: "Options", bundle: .module, comment: "Title of the sheet with the settings for the next picture")
    }

    static var reset: String {
        String(localized: "Reset", bundle: .module, comment: "Button that sets every option back to how it comes")
    }

    static var model: String {
        String(localized: "Model", bundle: .module, comment: "Heading over the AI models to choose from")
    }

    static func control(_ control: MediaControl) -> String {
        switch control.meaning {
        case .shape: String(localized: "Shape", bundle: .module, comment: "Heading over the shapes a picture can have, such as square or tall")
        case .resolution: String(localized: "Resolution", bundle: .module, comment: "Heading over how many pixels a picture gets")
        case .quality: String(localized: "Quality", bundle: .module, comment: "Heading over how carefully a picture is made")
        case .count: String(localized: "How many", bundle: .module, comment: "Heading over how many pictures to make at once")
        case .background: String(localized: "Background", bundle: .module, comment: "Heading over what is behind the subject of a picture")
        case .format: String(localized: "File type", bundle: .module, comment: "Heading over JPEG, PNG and WebP")
        case .compression: String(localized: "Compression", bundle: .module, comment: "Name of a slider for how small the file is")
        case .thinking: String(localized: "Thinking", bundle: .module, comment: "Heading over how long the AI model thinks before it draws")
        case .detail: String(localized: "Detail", bundle: .module, comment: "Heading over how much detail a picture has")
        case .likeness: String(localized: "Keep faces close to the photo", bundle: .module, comment: "Switch that makes people in an edited photo look more like the original")
        case .strictness: String(localized: "Content filter", bundle: .module, comment: "Heading over how strict the AI provider's content filter is")
        case .region: regionTitle
        case nil: control.label ?? control.id.capitalized
        }
    }

    /// What one answer of a control is called on the screen.
    static func option(_ option: MediaOption, of control: MediaControl) -> String {
        switch option.value {
        case .number(let number): return number.formatted()
        case .flag(let flag): return option.label ?? (flag ? on : off)
        case .word(let word):
            if control.meaning == .shape, word.contains(":") { return word }
            return named(word, of: control) ?? option.label ?? word.uppercased()
        }
    }

    private static var on: String { String(localized: "On", bundle: .module, comment: "A setting that is on") }
    private static var off: String { String(localized: "Off", bundle: .module, comment: "A setting that is off") }

    private static func named(_ word: String, of control: MediaControl) -> String? {
        switch word {
        case "auto": String(localized: "Automatic", bundle: .module, comment: "The AI chooses this setting by itself")
        case "transparent": String(localized: "Cut out", bundle: .module, comment: "Background choice: the subject alone on a transparent background")
        case "opaque": String(localized: "Filled", bundle: .module, comment: "Background choice: the picture always has a background")
        case "minimal": String(localized: "Minimal", bundle: .module, comment: "The least of a setting, such as thinking time")
        case "low": String(localized: "Low", bundle: .module, comment: "A low level of a setting, such as quality")
        case "medium": String(localized: "Medium", bundle: .module, comment: "A middle level of a setting, such as quality")
        case "high": String(localized: "High", bundle: .module, comment: "A high level of a setting, such as quality")
        case "xhigh": String(localized: "Very high", bundle: .module, comment: "A very high level of a setting, such as quality")
        case "max": String(localized: "Highest", bundle: .module, comment: "The highest level of a setting, such as quality")
        case "jpeg": "JPEG"
        case "webp": "WebP"
        default: nil
        }
    }

    /// What an answer is called for somebody who hears it: a shape says which way it stands.
    static func spoken(_ option: MediaOption, of control: MediaControl) -> String {
        guard control.meaning == .shape, let ratio = option.ratio, let word = option.value.word else {
            return MediaWords.option(option, of: control)
        }
        let sides = word.split(separator: ":").joined(separator: " : ")
        if ratio > 1.01 {
            return String(localized: "Tall, \(sides)", bundle: .module, comment: "VoiceOver name of a picture shape that is taller than wide; the placeholder is its ratio, such as 9 : 16")
        }
        if ratio < 0.99 {
            return String(localized: "Wide, \(sides)", bundle: .module, comment: "VoiceOver name of a picture shape that is wider than tall; the placeholder is its ratio, such as 16 : 9")
        }
        return String(localized: "Square", bundle: .module, comment: "VoiceOver name of a square picture shape")
    }
}
