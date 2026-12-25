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
  // Kompakt: the sheet gets the screen and keeps its size whatever opens on top of it.
  func testKompaktAreaPopoversAndEdges() {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .landscapeLeft
    var app = XCUIApplication()
    func launch(_ extra: [String] = []) {
      app.terminate()
      app = XCUIApplication()
      app.launchArguments = ["-Test", "-NWKompaktStart", "NO"] + extra
      app.launch()
      XCTAssertTrue(app.otherElements["Zeichenfläche"].firstMatch.waitForExistence(timeout: 20))
      sleep(1)
    }
    func button(_ name: String) -> XCUIElement {
      app.buttons[name].firstMatch
    }
    var canvas: XCUIElement { app.otherElements["Zeichenfläche"].firstMatch }
    func at(_ x: Double, _ y: Double) -> XCUICoordinate {
      canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }
    func close() {
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
      sleep(1)
    }
    launch()
    button("Ansicht").tap()
    button("Werkzeuge links").tap()
    close()
    let screen = app.windows.firstMatch.frame
    let full = canvas.frame
    let share = full.width * full.height / (screen.width * screen.height)
    let text = String(
      format: "Zeichenfläche %.0f × %.0f von %.0f × %.0f = %.1f %%", full.width, full.height,
      screen.width, screen.height, share * 100)
    print("FLÄCHE " + text)
    let note = XCTAttachment(string: text)
    note.name = "Fläche"
    note.lifetime = .keepAlways
    add(note)
    XCTAssertGreaterThanOrEqual(share, 0.88, text)
    func same(_ state: String) { XCTAssertEqual(canvas.frame, full, state) }
    shot("10 Kompakt")

    at(0.3, 0.3).press(forDuration: 0.05, thenDragTo: at(0.5, 0.4))
    for (tool, picture) in [("Stift", "11 Stift"), ("Radierer", "12 Radierer"), ("Text", "13 Text")] {
      if !button(tool).isSelected { button(tool).tap() }
      button(tool).tap()
      sleep(1)
      same(tool)
      shot(picture)
      close()
      if tool == "Text" { button("Stift").tap() }
    }
    for (name, picture) in [
      ("Formen", "14 Formen"), ("Einfügen", "15 Einfügen"), ("Mehr", "16 Mehr"),
      ("Ansicht", "17 Ansicht"), ("Übersicht", "18 Übersicht"),
      ("Seite", "19 Seitenmenü"), ("Notizbuch", "19 Notizbuchmenü"), ("Stiftfarbe", "20 Farbe"),
    ] {
      button(name).tap()
      sleep(1)
      same(name)
      XCTAssertEqual(app.keyboards.count, 0, name + " ohne Tastatur")
      shot(picture)
      close()
    }
    button("Mehr").tap()
    button("Kurzhilfe").tap()
    sleep(1)
    shot("21 Kurzhilfe")
    close()
    button("Ansicht").tap()
    button("Unterrichtstimer").tap()
    sleep(2)
    shot("22 Timer")
    button("Start").tap()
    sleep(2)
    same("Timer läuft")
    shot("23 Timer läuft")

    button("Auswahl").tap()
    at(0.4, 0.35).tap()
    sleep(1)
    same("Auswahlleiste")
    shot("24 Auswahl")

    button("Text").tap()
    at(0.3, 0.6).tap()
    app.typeText("Unten auf dem Blatt")
    sleep(1)
    same("Tastatur und Textleiste")
    shot("25 Textleiste und Tastatur")
    button("Fertig").tap()
    button("Einfügen").tap()
    button("Tabelle").tap()
    sleep(1)
    same("Tabelle")
    shot("26 Tabelle")
    button("Fertig").tap()

    button("Seiten ein- oder ausklappen").tap()
    sleep(1)
    same("Seitenspalte schwebt")
    shot("27 Seitenspalte")
    button("Seiten ein- oder ausklappen").tap()
    button("Notizbuch").tap()
    button("Alle Notizbücher anzeigen …").tap()
    sleep(1)
    same("Alle Hefte")
    shot("28 Alle Hefte")
    button("Zurück zur Seite").tap()
    button("Suche").tap()
    sleep(1)
    shot("29 Suche")
    button("Esc").tap()
    button("Mehr").tap()
    close()
    sleep(1)

    for (edge, picture) in [("rechts", "30 rechts"), ("oben", "31 oben"), ("unten", "32 unten")] {
      button("Ansicht").tap()
      button("Werkzeuge " + edge).tap()
      close()
      shot(picture)
    }
    button("Ansicht").tap()
    button("Werkzeuge links").tap()
    close()
    button("Ansicht").tap()
    button("Klassenansicht").tap()
    sleep(1)
    XCTAssertFalse(button("Notizbuch").exists)
    shot("33 Klassenansicht")
    button("Ansicht beenden").tap()
    button("Ansicht").tap()
    button("Fokus").tap()
    sleep(1)
    shot("34 Fokus")
    button("Fokus beenden").tap()

    launch(["-AquaTheme", "Dunkel"])
    shot("40 Dunkel")
    for (name, picture) in [
      ("Ansicht", "41 Dunkel Ansicht"), ("Übersicht", "42 Dunkel Übersicht"),
      ("Einfügen", "43 Dunkel Einfügen"),
    ] {
      button(name).tap()
      sleep(1)
      shot(picture)
      close()
    }
    button("Stift").tap()
    sleep(1)
    shot("44 Dunkel Stift")
    close()
    XCUIDevice.shared.orientation = .portrait
    sleep(2)
    shot("45 Dunkel hoch")
    button("Seiten ein- oder ausklappen").tap()
    sleep(1)
    shot("46 Dunkel hoch mit Seiten")
    XCUIDevice.shared.orientation = .landscapeLeft
  }
  func testColorsAndBackup() {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .landscapeLeft
    let app = XCUIApplication()
    app.launchArguments = ["-Test"]
    app.launch()
    let canvas = app.otherElements["Zeichenfläche"].firstMatch
    XCTAssertTrue(canvas.waitForExistence(timeout: 20))
    func at(_ x: Double, _ y: Double) -> XCUICoordinate {
      canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }
    let pen = app.buttons["Stiftfarbe"].firstMatch
    pen.tap()
    app.buttons["Pantone Warm Red C"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Pantone Warm Red C"].firstMatch.waitForNonExistence(timeout: 5))
    XCTAssertEqual(pen.value as? String, "Pantone Warm Red C")
    app.buttons["Stift"].firstMatch.tap()
    if app.staticTexts["Stifteinstellungen"].exists { at(0.6, 0.9).tap() }
    at(0.3, 0.3).press(forDuration: 0.05, thenDragTo: at(0.5, 0.35))
    // Only the marked word changes its color.
    app.buttons["Text"].firstMatch.tap()
    at(0.35, 0.45).tap()
    app.typeText("Alpha Beta Gamma")
    sleep(1)
    app.textViews.firstMatch.coordinate(withNormalizedOffset: .zero)
      .withOffset(CGVector(dx: 75, dy: 16)).doubleTap()
    sleep(1)
    shot("50 Markiert")
    app.buttons["Schriftfarbe"].firstMatch.tap()
    sleep(1)
    shot("51 Textfarbe")
    app.buttons["Pantone 286 C"].firstMatch.tap()
    sleep(1)
    shot("52 Text gefärbt")
    app.buttons["Fertig"].firstMatch.tap()
    app.buttons["Mehr"].firstMatch.tap()
    app.buttons["Alle Notizbücher sichern …"].firstMatch.tap()
    sleep(4)
    shot("53 Sicherung speichern")
  }
}
