import Testing
@testable import plonk

struct ShotWindowSelectionTests {
    @Test func shiftClicksCanAddMultipleWindows() {
        var selection = ShotWindowSelection()
        selection.toggle(7)
        selection.toggle(12)
        #expect(selection.ids == [7, 12])
    }

    @Test func clickingAChosenWindowAgainRemovesIt() {
        var selection = ShotWindowSelection()
        selection.toggle(7)
        selection.toggle(12)
        selection.toggle(7)
        #expect(selection.ids == [12])
    }

    @Test func confirmingConsumesTheChosenWindows() {
        var selection = ShotWindowSelection()
        selection.toggle(7)
        let confirmed = selection.take()
        #expect(confirmed == [7])
        #expect(selection.ids.isEmpty)
    }
}
