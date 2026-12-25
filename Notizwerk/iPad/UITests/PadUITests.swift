import XCTest

// Drives the real app with fingers. Start argument "-Test" uses an empty library.
final class PadUITests: XCTestCase {
  func shot(_ name: String) {
    let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    a.name = name
    a.lifetime = .keepAlways
    add(a)
  }
  func testDrawWriteZoomAndImport() {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .landscapeLeft
    let app = XCUIApplication()
    app.launchArguments = ["-Test"]
    app.launch()
    let canvas = app.otherElements["Zeichenfläche"].firstMatch
    XCTAssertTrue(canvas.waitForExistence(timeout: 20))
    shot("1 Start")
    func at(_ x: Double, _ y: Double) -> XCUICoordinate {
      canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }
    func count() -> Int {
      Int((canvas.value as? String ?? "").components(separatedBy: " ")[0]) ?? -1
    }
    XCTAssertEqual(count(), 0)
    app.buttons["Zeichnen"].firstMatch.tap()
    app.buttons["Stift"].firstMatch.tap()
    at(0.4, 0.4).press(forDuration: 0.05, thenDragTo: at(0.6, 0.5))
    XCTAssertEqual(count(), 1)
    canvas.pinch(withScale: 1.6, velocity: 1)
    XCTAssertEqual(count(), 1, "Zoomen darf nicht zeichnen")
    shot("2 Strich und Zoom")
    app.buttons["Text"].firstMatch.tap()
    at(0.35, 0.65).tap()
    app.typeText("Hallo iPad")
    shot("3 Text mit Tastatur")
    XCTAssertEqual(count(), 2)
    app.buttons["Fertig"].firstMatch.tap()
    app.buttons["Einfügen"].firstMatch.tap()
    app.buttons["Tabelle"].firstMatch.tap()
    shot("4 Tabelle")
    app.buttons["Fertig"].firstMatch.tap()
    XCTAssertEqual(count(), 3)
    app.buttons["Einfügen"].firstMatch.tap()
    app.buttons["PDF als Objekt oder Seiten …"].firstMatch.tap()
    sleep(3)
    shot("5 Dateiauswahl")
  }
  func testPortrait() {
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = ["-Test"]
    app.launch()
    XCTAssertTrue(
      app.otherElements["Zeichenfläche"].firstMatch.waitForExistence(timeout: 20))
    sleep(1)
    shot("6 Hochformat")
    app.buttons["Seiten ein- oder ausklappen"].tap()
    sleep(1)
    shot("7 Hochformat mit Seiten")
  }
}
