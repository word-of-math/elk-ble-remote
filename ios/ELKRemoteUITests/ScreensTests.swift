import XCTest

/// Walks through the app with simulated lights and takes a picture of every screen.
final class ScreensTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-simulatedLights"] + extra
        app.launch()
        return app
    }

    @MainActor
    private func picture(_ name: String) {
        // Let animations settle first.
        Thread.sleep(forTimeInterval: 1.5)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func add(_ bluetoothName: String, named name: String, in app: XCUIApplication, pictures: Bool = false) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", bluetoothName)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "\(bluetoothName) isn't in the list")
        row.tap()
        XCTAssertTrue(app.navigationBars["Name this light"].waitForExistence(timeout: 20), "It never asked for a name")
        let field = app.textFields.firstMatch
        if !app.keyboards.firstMatch.waitForExistence(timeout: 5) { field.tap() }
        field.typeText(name)
        if pictures { picture("3 name") }
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Add a light"].waitForExistence(timeout: 20))
    }

    @MainActor
    private func addThreeLights(in app: XCUIApplication, pictures: Bool = false) {
        app.buttons["Add a light"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'MELK'")).firstMatch.waitForExistence(timeout: 20))
        if pictures { picture("2 add") }
        add("MELK-OA10", named: "Headboard", in: app, pictures: pictures)
        add("ELK-BLEDOM", named: "Left nightstand", in: app)
        add("ELK-BLEDOM", named: "Right nightstand", in: app)
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(card("Right nightstand", in: app).waitForExistence(timeout: 20))
    }

    @MainActor
    private func card(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
    }

    @MainActor
    func testAddingNamingAndControllingLights() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Add your first light"].waitForExistence(timeout: 20))
        picture("1 empty")
        addThreeLights(in: app, pictures: true)
        picture("4 three lights")

        app.buttons["Movie"].tap()
        XCTAssertTrue(app.buttons["Headboard, 30%"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Left nightstand, 18%"].exists)
        picture("5 movie")

        app.sliders["Brightness"].adjust(toNormalizedSliderPosition: 0.8)
        app.buttons["Wave"].tap()
        XCTAssertTrue(app.staticTexts["Lights that show one color at a time fade instead."].waitForExistence(timeout: 20))
        picture("6 wave")

        app.buttons["Still"].tap()
        card("Headboard", in: app).tap()
        XCTAssertTrue(app.staticTexts["Changing Headboard. Tap others to add them."].waitForExistence(timeout: 20))
        let field = app.otherElements["Color"]
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: field.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.1)))
        XCTAssertEqual(field.value as? String, "Sky Blue")
        picture("7 one light")

        app.buttons["Change all"].tap()
        app.buttons["Turn off"].tap()
        XCTAssertTrue(app.buttons["Headboard, Off"].waitForExistence(timeout: 20))
        picture("8 off")
        app.buttons["Turn on"].tap()

        app.buttons["Settings for Headboard"].tap()
        XCTAssertTrue(app.switches["Quiet connect"].waitForExistence(timeout: 20))
        picture("9 light settings")
        app.navigationBars.buttons["Done"].tap()

        app.buttons["App settings"].tap()
        XCTAssertTrue(app.switches["Stay connected in the background"].waitForExistence(timeout: 20))
        picture("10 app settings")
        app.navigationBars.buttons["Done"].tap()
    }

    @MainActor
    func testSavingALookAndForgettingALight() throws {
        let app = launch()
        addThreeLights(in: app)
        app.buttons["Save this look"].tap()
        let alert = app.alerts["Name this look"]
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        alert.textFields.firstMatch.typeText("Date night")
        alert.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Date night"].waitForExistence(timeout: 20))

        app.buttons["Settings for Left nightstand"].tap()
        let forget = app.buttons["Forget this light"]
        XCTAssertTrue(forget.waitForExistence(timeout: 20))
        if !forget.isHittable { app.swipeUp() }
        forget.tap()
        XCTAssertTrue(app.buttons["Forget"].waitForExistence(timeout: 20))
        app.buttons["Forget"].tap()
        XCTAssertTrue(app.staticTexts["Changing both lights. Tap one to change it alone."].waitForExistence(timeout: 20))
    }

    @MainActor
    func testLargeText() throws {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        addThreeLights(in: app)
        picture("11 large text")
        app.swipeUp()
        picture("12 large text, lower")
    }

    /// Apple's own check for contrast, clipped text, small targets and missing labels.
    @MainActor
    func testAccessibility() throws {
        let app = launch()
        try app.performAccessibilityAudit()
        addThreeLights(in: app)
        try app.performAccessibilityAudit { issue in
            // The color field shows every color on purpose, so contrast doesn't apply to it.
            issue.auditType == .contrast && issue.element?.label == "Color"
        }
    }
}
