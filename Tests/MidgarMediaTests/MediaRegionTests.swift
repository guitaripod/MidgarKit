import Testing

@testable import MidgarMedia

@Suite struct MediaRegionTests {
    private let dot = MediaRegion.Mark.stroke(.init(points: [.init(x: 0.5, y: 0.5)], width: 0.1, erases: false))

    @Test func aNewRegionIsEmptyAndPaintMakesItMore() {
        var region = MediaRegion()
        #expect(region.isEmpty)
        region.add(dot)
        #expect(!region.isEmpty)
    }

    @Test func undoingTakesBackTheLastThingOnly() {
        var region = MediaRegion()
        region.add(.cell(4, isOn: true))
        region.add(.cell(0, isOn: true))
        region.undo()
        #expect(region.hasCell(4))
        #expect(!region.hasCell(0))
        region.undo()
        #expect(region.isEmpty)
        let hasMore = region.undo()
        #expect(!hasMore)
    }

    @Test func aCellIsAsTheLastWordOnItSays() {
        var region = MediaRegion()
        region.add(.everything(isOn: true))
        #expect(region.hasCell(7))
        region.add(.cell(7, isOn: false))
        #expect(!region.hasCell(7))
        #expect(region.hasCell(6))
        region.add(.everything(isOn: false))
        #expect(region.isEmpty)
    }

    @Test func theNineCellsCoverThePictureOnce() {
        let cells = (0..<9).map(MediaRegion.cell)
        #expect(abs(cells.map { $0.width * $0.height }.reduce(0, +) - 1) < 1e-9)
        #expect(cells[2].x > 0.6 && cells[2].y == 0)
        #expect(cells[6].x == 0 && cells[6].y > 0.6)
    }
}
