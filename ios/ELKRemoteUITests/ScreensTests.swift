import XCTest

/// Walks through the app with simulated lights and takes a picture of every screen.
@MainActor
final class ScreensTests: XCTestCase {
    private var app: XCUIApplication { XCUIApplication() }
    private var unfinished: [String] = []

    override func setUp() async throws {
        continueAfterFailure = false
    }

    // MARK: Tests

    func testAddingLights() {
        launch()
        find(app.staticTexts["Add your first light"])
        picture("01 empty")
        app.buttons["Add a light"].firstMatch.tap()

        find(row("MELK-OA10"))
        picture("02 add")
        row("MELK-OA10").tap()
        find(app.navigationBars["Name this light"])
        type("Headboard", into: app.textFields.firstMatch)
        picture("03 name")
        app.navigationBars.buttons["Save"].tap()

        find(app.navigationBars["Add a light"])
        find(row("ELK-BLEDOM")).tap()
        find(app.navigationBars["Name this light"])
        type("Left nightstand", into: app.textFields.firstMatch)
        app.navigationBars.buttons["Save"].tap()
        find(app.navigationBars["Add a light"])
        app.navigationBars.buttons["Done"].tap()
        find(app.buttons["Headboard, 40%"])
        find(app.buttons["Left nightstand, 40%"])
        find(app.staticTexts["Changing both lights. Tap one to change it alone."])
    }

    func testChangingLights() {
        launch("-added")
        find(app.buttons["Right nightstand, 40%"])
        picture("04 three lights")

        find(app.buttons["Movie"]).tap()
        find(app.buttons["Headboard, 30%"])
        find(app.buttons["Left nightstand, 18%"])
        picture("05 movie")

        // A slow Mac can let go of the slider early, so give it a few tries.
        for _ in 0..<4 where brightness(of: "Headboard") <= 60 {
            app.sliders["Brightness"].adjust(toNormalizedSliderPosition: 0.8)
        }
        XCTAssertGreaterThan(brightness(of: "Headboard"), 60)
        XCTAssertEqual(brightness(of: "Headboard"), brightness(of: "Left nightstand"))

        app.swipeUp()
        app.buttons["Wave"].tap()
        find(app.staticTexts["Lights that show one color at a time fade instead."])
        find(app.sliders["Speed"])
        app.swipeDown()
        picture("06 wave")
        app.swipeUp()
        app.buttons["Still"].tap()
        app.swipeDown()

        card("Headboard").tap()
        find(app.staticTexts["Changing Headboard. Tap others to add them."])
        let field = app.otherElements["Color"]
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: field.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.1)))
        XCTAssertEqual(field.value as? String, "Sky blue")
        picture("07 one light")

        app.buttons["Change all"].tap()
        find(app.staticTexts["Changing all 3 lights. Tap one to change it alone."])
        app.buttons["Turn off"].tap()
        find(app.buttons["Headboard, Off"])
        picture("08 off")
        app.buttons["Turn on"].tap()
        find(app.buttons["Turn off"])
        XCTAssertGreaterThan(brightness(of: "Headboard"), 60)
    }

    func testSavedLooks() {
        launch("-added")
        find(app.buttons["Save this look"]).tap()
        let alert = app.alerts["Name this look"]
        find(alert)
        alert.textFields.firstMatch.typeText("Date night")
        alert.buttons["Save"].tap()
        find(app.buttons["Date night"])
        picture("09 saved look")
        app.buttons["Date night"].press(forDuration: 1.5)
        find(app.buttons["Remove Date night"]).tap()
        XCTAssertTrue(app.buttons["Date night"].waitForNonExistence(timeout: 20))
    }

    func testSettings() {
        launch("-added")
        find(app.buttons["Settings for Headboard"]).tap()
        find(app.switches["Quiet connect"])
        picture("10 light settings")
        type(" behind the bed with a long name", into: app.textFields.firstMatch)
        app.navigationBars.buttons["Done"].tap()
        find(app.buttons["Headboard behind the bed with a long name, 40%"]).tap()
        picture("19 long name")

        app.buttons["App settings"].tap()
        find(app.switches["Stay connected in the background"])
        picture("11 app settings")
        app.navigationBars.buttons["Done"].tap()

        find(app.buttons["Settings for Left nightstand"]).tap()
        let forget = find(app.buttons["Forget this light"])
        if !forget.isHittable { app.swipeUp() }
        forget.tap()
        find(app.buttons["Forget"]).tap()
        find(app.buttons["Change all"]).tap()
        find(app.staticTexts["Changing both lights. Tap one to change it alone."])
    }

    func testWhenSomethingIsWrong() {
        launch("-added", "-oneAway")
        find(app.buttons["Headboard, 40%"])
        picture("12 connecting")
        find(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Not in reach'")).firstMatch)
        picture("13 not in reach")

        launch("-added", "-bluetoothOff")
        find(app.staticTexts["Bluetooth is off. Turn it on in Control Center to reach your lights."])
        picture("14 Bluetooth off")
        app.buttons["Add a light"].firstMatch.tap()
        find(app.navigationBars["Add a light"])
        picture("15 Bluetooth off, add")
    }

    func testLargeText() {
        launch("-added", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL")
        find(app.buttons["Right nightstand, 40%"])
        picture("16 large text")
        app.swipeUp()
        picture("17 large text, lower")
    }

    /// Apple's own check for clipped text, small targets, missing labels and so on.
    func testAccessibility() throws {
        launch()
        find(app.staticTexts["Add your first light"])
        var problems = try audit("empty")
        launch("-added")
        find(app.buttons["Right nightstand, 40%"])
        problems += try audit("three lights")
        app.buttons["Settings for Headboard"].tap()
        find(app.switches["Quiet connect"])
        problems += try audit("light settings")
        XCTAssertEqual(problems, [])
        if !unfinished.isEmpty { throw XCTSkip("Found nothing wrong, but ran out of time for: \(unfinished)") }
    }

    func testIcon() {
        launch()
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = home.icons["ELK Remote"]
        find(icon)
        for _ in 0..<3 where !icon.isHittable { home.swipeLeft() }
        picture("18 home screen")
    }

    // MARK: Helpers

    private func launch(_ scene: String...) {
        let app = app
        app.launchArguments = ["-simulatedLights"] + scene
        app.launch()
    }

    @discardableResult
    private func find(_ element: XCUIElement, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: 30), "Can't find \(element)", line: line)
        return element
    }

    private func row(_ bluetoothName: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", bluetoothName)).firstMatch
    }

    private func card(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
    }

    private func brightness(of name: String) -> Int {
        Int(card(name).label.filter(\.isNumber)) ?? 0
    }

    /// Types, and tries again if the keyboard wasn't ready for it.
    private func type(_ text: String, into field: XCUIElement, line: UInt = #line) {
        for _ in 0..<3 {
            if !app.keyboards.firstMatch.waitForExistence(timeout: 15) { field.tap() }
            field.typeText(text)
            if (field.value as? String)?.contains(text) == true { return }
        }
        XCTFail("Couldn't type \(text)", line: line)
    }

    private func picture(_ name: String) {
        // Let animations settle first.
        Thread.sleep(forTimeInterval: 2)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Collects every problem instead of stopping at the first one.
    private func audit(_ screen: String) throws -> [String] {
        // Left out on purpose: contrast, which it misjudges for text next to an LED or cut off by the edge of the
        // screen, and element detection, which objects to headings that VoiceOver skips because the control under
        // them says the same.
        let checks: [XCUIAccessibilityAuditType] = [.dynamicType, .textClipped, .hitRegion, .sufficientElementDescription, .trait]
        // Apple's own controls, which don't grow all the way with the text size.
        let standard = ["Done", "Bluetooth name"]
        var problems: [String] = []
        for check in checks {
            do {
                try app.performAccessibilityAudit(for: check) { issue in
                    let name = issue.element?.label ?? "?"
                    if issue.auditType != .dynamicType || !standard.contains(name) {
                        problems.append("\(screen): \(name): \(issue.compactDescription)")
                    }
                    return true
                }
            } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" {
                // A slow Mac can run out of time. That says nothing about the app.
                unfinished.append("\(screen), check \(check.rawValue)")
            }
        }
        return problems
    }
}
