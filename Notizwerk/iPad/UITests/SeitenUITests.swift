import XCTest

// Side column: sideways swipe opens the commands, new pages go to the tapped folder.
final class SeitenUITests: XCTestCase {
  func testSwipeAndPlace() {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .landscapeLeft
    let app = XCUIApplication()
    app.launchArguments = ["-Test", "-NWDesign", "Aqua Modern"]
    app.launch()
    XCTAssertTrue(app.otherElements["Zeichenfläche"].firstMatch.waitForExistence(timeout: 20))
    func shot(_ name: String) {
      let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      a.name = name
      a.lifetime = .keepAlways
      add(a)
    }
    func row(_ part: String) -> XCUIElement {
      app.buttons.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }
    func drag(_ e: XCUIElement, _ dx: Double, _ dy: Double) {
      let from = e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: dx, dy: dy)))
    }
    let newPage = app.buttons["Neue Seite"].firstMatch
    let rename = app.buttons["Umbenennen"].firstMatch
    func dismiss() {
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.6)).tap()
      XCTAssertTrue(rename.waitForNonExistence(timeout: 5))
    }

    app.buttons["Gliedern"].firstMatch.tap()
    app.buttons["Neuer Ordner"].firstMatch.tap()
    let name = app.textFields["Name"].firstMatch
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    sleep(2)
    shot("Neuer Ordner")
    app.typeText("Chemie\n")
    let folder = row("Ordner Chemie")
    XCTAssertTrue(folder.waitForExistence(timeout: 5))
    folder.tap()
    newPage.tap()
    XCTAssertTrue(row("Ordner Chemie, 1 Seiten").waitForExistence(timeout: 5), "Seite im Ordner")

    let first = row("01, Meine")
    XCTAssertFalse(first.isSelected)
    first.tap()
    let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: first)
    XCTAssertEqual(XCTWaiter().wait(for: [chosen], timeout: 5), .completed, "Tippen wählt")
    newPage.tap()
    XCTAssertTrue(row("Ordner Chemie, 1 Seiten").exists, "nach Öffnen wieder im Heft")
    XCTAssertFalse(rename.exists)

    for dx in [-140.0, 140] {
      drag(first, dx, 0)
      XCTAssertTrue(rename.waitForExistence(timeout: 5), "Wischen öffnet die Befehle")
      XCTAssertGreaterThanOrEqual(rename.frame.height, 44)
      shot(dx < 0 ? "Menü Seite" : "Menü Seite nach rechts")
      dismiss()
    }
    drag(first, -140, 0)
    rename.tap()
    XCTAssertTrue(app.textFields["Name"].firstMatch.waitForExistence(timeout: 5), "Name wird in der Zeile geändert")
    sleep(1)
    app.typeText("\n")
    XCTAssertTrue(app.textFields["Name"].firstMatch.waitForNonExistence(timeout: 5))
    drag(row("Ordner Chemie"), -140, 0)
    XCTAssertTrue(app.buttons["Neuer Ordner"].firstMatch.waitForExistence(timeout: 5))
    shot("Menü Ordner")
    dismiss()
    first.press(forDuration: 1)
    XCTAssertTrue(rename.waitForExistence(timeout: 5), "langes Drücken geht weiter")
    shot("Langes Drücken")
    dismiss()

    for _ in 0..<14 { newPage.tap() }
    sleep(1)
    let middle = row("15, ")  // Next to the new page, which is in the middle.
    XCTAssertTrue(middle.waitForExistence(timeout: 5))
    let before = middle.frame.minY
    drag(middle, 0, 130)  // Stays in view, rows outside do not exist.
    sleep(1)
    XCTAssertGreaterThan(middle.frame.minY, before + 60, "senkrechtes Wischen blättert")
    XCTAssertFalse(rename.exists)
    shot("Geblättert")
    newPage.press(forDuration: 1)
    XCTAssertTrue(app.buttons["A4 Quer"].firstMatch.waitForExistence(timeout: 5), "andere Formate")
    shot("Papierformate")
  }
}
