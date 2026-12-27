import Foundation
import Testing

@testable import MidgarMedia

@Suite struct MediaRecipeTests {
    private let shape = MediaControl(
        "shape", wire: "aspect_ratio",
        options: [MediaOption("auto"), MediaOption("1:1", ratio: 1), MediaOption("9:16", ratio: 16.0 / 9)], standard: "auto",
        isMain: true)
    private let background = MediaControl(
        "background",
        options: [MediaOption("auto"), MediaOption("transparent", narrows: ["format": ["png", "webp"]])], standard: "auto")
    private let format = MediaControl(
        "format", wire: "output_format", options: [MediaOption("jpeg"), MediaOption("png"), MediaOption("webp")],
        standard: "jpeg")
    private let count = MediaControl(
        "count", wire: "n", options: (1...4).map { MediaOption(.number(Double($0)), price: Double($0)) }, standard: 1)
    private let likeness = MediaControl("likeness", kind: .toggle, standard: false, needsReference: true)
    private let compression = MediaControl("compression", kind: .range, least: 0, most: 100, stride: 10, standard: 90)

    private var model: MediaModel {
        MediaModel(
            id: "standard", name: "Standard", price: 1, references: 4,
            controls: [shape, background, format, count, likeness, compression, MediaControl("region", kind: .region, standard: false)])
    }

    @Test func nothingTouchedSendsNothingAndCostsThePrice() {
        let recipe = MediaRecipe(model: "standard")
        #expect(recipe.isStandard(in: model) && recipe.fields(in: model, hasReference: true).isEmpty)
        #expect(recipe.price(in: model) == 1 && recipe.ratio(in: model) == nil)
    }

    @Test func aChoiceIsSentUnderTheNameTheModelGaveIt() {
        var recipe = MediaRecipe(model: "standard")
        recipe.set(shape, to: "9:16", in: model)
        recipe.set(count, to: 3, in: model)
        #expect(recipe.fields(in: model, hasReference: false) == ["aspect_ratio": "9:16", "n": 3])
        #expect(recipe.price(in: model) == 3 && recipe.ratio(in: model) == 16.0 / 9)
        recipe.set(shape, to: "auto", in: model)
        #expect(recipe.changed(in: model).map(\.id) == ["count"])
    }

    @Test func everyAnswerSaysWhatTheWholeWouldCostWithIt() {
        let size = MediaControl(
            "resolution", options: [MediaOption("1K"), MediaOption("2K", price: 2), MediaOption("4K", price: 4, narrows: ["count": [1]])],
            standard: "1K")
        let model = MediaModel(id: "standard", name: "Standard", price: 1, controls: [size, count, shape])
        #expect(size.hasPrices && count.hasPrices && !shape.hasPrices)
        var recipe = MediaRecipe(model: "standard")
        #expect(size.options.map { recipe.price(in: model, with: size, at: $0.value) } == [1, 2, 4])
        recipe.set(count, to: 3, in: model)
        #expect(size.options.map { recipe.price(in: model, with: size, at: $0.value) } == [3, 6, 4])
        recipe.set(size, to: "2K", in: model)
        #expect(count.options.map { recipe.price(in: model, with: count, at: $0.value) } == [2, 4, 6, 8])
        #expect(recipe.price(in: model) == 6)
    }

    @Test func aTransparentGroundMovesTheFormatAndHoldsItThere() {
        var recipe = MediaRecipe(model: "standard")
        recipe.set(background, to: "transparent", in: model)
        #expect(recipe.value(of: format) == "png")
        #expect(recipe.open(format, in: model).map(\.value) == ["png", "webp"])
        recipe.set(background, to: "auto", in: model)
        #expect(recipe.open(format, in: model).count == 3)
    }

    @Test func whatAModelDoesNotTakeIsRefusedAndARangeStopsAtItsStops() {
        var recipe = MediaRecipe(model: "standard")
        recipe.set(shape, to: "7:3", in: model)
        #expect(recipe.isStandard(in: model))
        recipe.set(compression, to: 87, in: model)
        #expect(recipe.isStandard(in: model))
        recipe.set(compression, to: 412, in: model)
        #expect(recipe.value(of: compression) == 100)
    }

    @Test func whatNeedsAPictureIsLeftOutWithoutOne() {
        var recipe = MediaRecipe(model: "standard")
        recipe.set(likeness, to: true, in: model)
        #expect(recipe.fields(in: model, hasReference: false).isEmpty)
        #expect(recipe.fields(in: model, hasReference: true) == ["likeness": true])
        #expect(!model.controls(hasReference: false).more.contains { $0.id == "likeness" })
    }

    @Test func goingToAnotherModelKeepsTheWishesItCanGrant() {
        var recipe = MediaRecipe(model: "standard")
        recipe.set(shape, to: "9:16", in: model)
        recipe.set(background, to: "transparent", in: model)
        let plain = MediaModel(id: "max", name: "Max", controls: [shape])
        let moved = recipe.settled(for: plain)
        #expect(moved.model == "max" && moved.choices == ["shape": "9:16"])
        #expect(moved.settled(for: model).value(of: format) == "jpeg")
    }

    @Test func anOlderAppPassesOverWhatItDoesNotKnow() throws {
        let served = Data(
            """
            {"models":[
              {"id":"a","name":"A","price":2,"sketches":true,"controls":[
                {"id":"shape","kind":"choice","options":[{"value":"1:1","ratio":1},{"value":"2:3","ratio":1.5}],"standard":"1:1","main":true},
                {"id":"mood","kind":"hologram","standard":1},
                {"id":"grain","kind":"range","label":"Grain","least":0,"most":10,"standard":3},
                {"id":"lonely","kind":"choice","options":[{"value":"x"}],"standard":"x"}]},
              {"name":"no id"},
              {"id":"b","name":"B","makes":"smell"}]}
            """.utf8)
        let catalog = try JSONDecoder().decode(MediaCatalog.self, from: served)
        #expect(catalog.models.map(\.id) == ["a"])
        #expect(catalog.models[0].controls.map(\.id) == ["shape", "grain"])
        let again = try JSONDecoder().decode(MediaCatalog.self, from: JSONEncoder().encode(catalog))
        #expect(again == catalog)
    }
}
