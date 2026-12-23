import XCTest

final class PortholeUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func text(_ s: String) -> XCUIElement { app.webViews.staticTexts[s] }
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
    private func launch(_ args: [String]) {
        app.launchArguments = args
        app.launch()
    }
    private func openTestSite(block: Bool = true) {
        launch(["-site", "http://localhost:8000/index.html", "-blockOutside", block ? "YES" : "NO"])
        XCTAssertTrue(text("Front page").waitForExistence(timeout: 40))
    }
    private func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    func test1FirstLaunchAsksForASite() {
        launch([])
        let field = app.textFields["address"]
        XCTAssertTrue(field.waitForExistence(timeout: 40))
        shot("1-setup")
        field.tap()
        field.typeText("nonsense\n")
        XCTAssertTrue(app.staticTexts["That isn't a web address. Try something like example.com."]
            .waitForExistence(timeout: 5))
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8))
        field.typeText("localhost:8000/index.html\n")
        XCTAssertTrue(text("Front page").waitForExistence(timeout: 40))
        sleep(1)
        shot("2-site")
        // The choice is remembered
        app.terminate()
        app.launch()
        XCTAssertTrue(text("Front page").waitForExistence(timeout: 40))
    }

    func test2SwipeBack() {
        openTestSite()
        app.webViews.links["Second page"].tap()
        XCTAssertTrue(text("Page two").waitForExistence(timeout: 20))
        at(1, 420).press(forDuration: 0.05, thenDragTo: at(330, 420))
        XCTAssertTrue(text("Front page").waitForExistence(timeout: 20))
    }

    func test3PullToRefresh() {
        openTestSite()
        XCTAssertTrue(text("Loads 1").exists)
        at(200, 330).press(forDuration: 0.05, thenDragTo: at(200, 760))
        XCTAssertTrue(text("Loads 2").waitForExistence(timeout: 20))
    }

    func test4OutsideLinksBlocked() {
        openTestSite()
        for link in ["Other site", "Other window"] {
            app.webViews.links[link].tap()
            XCTAssertTrue(app.staticTexts["Blocked link to 127.0.0.1"].waitForExistence(timeout: 5), link)
            if link == "Other site" { shot("3-blocked") }
            sleep(3)
            XCTAssertTrue(text("Front page").exists)
        }
    }

    func test5OutsideLinksOpenSafari() {
        openTestSite(block: false)
        app.webViews.links["Other site"].tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 40))
    }

    func test6CornerOpensPicker() {
        openTestSite()
        // Three taps elsewhere do nothing
        text("Front page").tap(withNumberOfTaps: 3, numberOfTouches: 1)
        XCTAssertFalse(app.textFields["address"].waitForExistence(timeout: 3))
        text("Menu").tap(withNumberOfTaps: 2, numberOfTouches: 1)
        XCTAssertFalse(app.textFields["address"].waitForExistence(timeout: 3))
        text("Menu").tap(withNumberOfTaps: 3, numberOfTouches: 1)
        XCTAssertTrue(app.textFields["address"].waitForExistence(timeout: 10))
        sleep(1)
        shot("4-picker")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(text("Front page").waitForExistence(timeout: 10))
    }

    func test7BadSiteOffersAWayOut() {
        launch(["-site", "http://localhost:8001/"])
        XCTAssertTrue(app.buttons["Change site"].waitForExistence(timeout: 40))
        shot("5-error")
        app.buttons["Change site"].tap()
        XCTAssertTrue(app.textFields["address"].waitForExistence(timeout: 10))
    }
}
