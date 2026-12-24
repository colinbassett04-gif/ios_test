import XCTest

final class MellowUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private var board: String { app.otherElements["board"].value as? String ?? "" }
    private var score: String { app.staticTexts["score"].label }
    private var undo: XCUIElement { app.buttons["Undo"] }

    private func launch(_ args: [String] = []) {
        app.launchArguments = args
        app.launch()
        XCTAssertTrue(app.otherElements["board"].waitForExistence(timeout: 60))
        sleep(1)
    }

    /// Swipes round until the board has changed `count` times.
    private func play(_ count: Int) {
        var made = 0
        for i in 0..<count * 4 where made < count {
            let before = board
            switch i % 4 {
            case 0: app.swipeLeft()
            case 1: app.swipeDown()
            case 2: app.swipeRight()
            default: app.swipeUp()
            }
            usleep(500_000)
            if board != before { made += 1 }
        }
        XCTAssertEqual(made, count)
    }

    func testClosingTheAppKeepsTheGameAndUndo() {
        launch(["-fresh"])
        XCTAssertFalse(undo.isEnabled)
        let first = board
        play(1)
        let second = board
        play(7)
        let last = board, lastScore = score

        app.terminate()
        launch()
        XCTAssertEqual(board, last, "the game should resume where it was")
        XCTAssertEqual(score, lastScore)

        for _ in 0..<7 { undo.tap(); usleep(400_000) }
        XCTAssertEqual(board, second, "undo should still work after reopening")
        undo.tap()
        usleep(400_000)
        XCTAssertEqual(board, first)
        XCTAssertFalse(undo.isEnabled)
    }

    func testNewGameAsksFirst() {
        launch(["-fresh"])
        play(3)
        let before = board
        app.buttons["New game"].tap()
        XCTAssertTrue(app.staticTexts["Start a new game? This one will be lost."].waitForExistence(timeout: 5))
        XCTAssertEqual(board, before)
        app.buttons.matching(identifier: "New game").allElementsBoundByIndex.last!.tap()
        sleep(1)
        XCTAssertEqual(score, "0")
        XCTAssertFalse(undo.isEnabled)
    }

    func testGameOverCanBeUndone() {
        // One swipe right fills the last gap; whichever tile appears there, nothing matches it.
        launch(["-board", "3,4,5,0,4,5,6,7,5,6,7,8,6,7,8,9"])
        app.swipeRight()
        XCTAssertTrue(app.staticTexts["No moves left"].waitForExistence(timeout: 10))
        undo.tap()
        sleep(1)
        XCTAssertFalse(app.staticTexts["No moves left"].exists)
        XCTAssertTrue(board.hasPrefix("Row 1: 8, 16, 32, empty"))
    }
}
