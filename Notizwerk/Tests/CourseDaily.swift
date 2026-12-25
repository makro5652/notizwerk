import AppKit

// Tasks, sharing, archive, co-teachers and the random choice against the real server.
extension CourseTest {
  static func pure() {
    var drawn = Set<String>()
    let all = ["a", "b", "c", "d"]
    var seen = [String]()
    for _ in 0..<4 {
      let r = Raffle.draw(all, drawn: drawn, absent: [])
      drawn = r.drawn
      seen.append(r.pick!)
    }
    check(Set(seen) == Set(all), "Niemand doppelt, bis alle dran waren \(seen)")
    check(Raffle.draw(all, drawn: drawn, absent: []).drawn.count == 1, "Neue Runde")
    check(Raffle.draw(all, drawn: ["a", "b", "c"], absent: ["d"]).drawn.count == 1, "Abwesende halten die Runde nicht auf")
    check(Raffle.draw(all, drawn: [], absent: Set(all)).pick == nil, "Niemand da")
    for (count, size, sizes) in [(27, 4, [4, 4, 4, 4, 4, 4, 3]), (26, 4, [4, 4, 4, 4, 4, 3, 3]), (3, 5, [3]), (9, 2, [2, 2, 2, 2, 1])] {
      let people = (0..<count).map(String.init)
      let groups = Raffle.groups(people, size: size)
      check(groups.map(\.count).sorted(by: >) == sizes && Set(groups.flatMap { $0 }) == Set(people), "Gruppen \(count)/\(size) \(groups.map(\.count))")
    }
    check(Raffle.titles(3, taken: ["Gruppe 2", "Labor"]) == ["Gruppe 1", "Gruppe 3", "Gruppe 4"], "Freie Gruppennamen")

    let now = Date.now.timeIntervalSince1970
    func row(_ id: Int, _ owner: String, _ state: String, _ due: Double?, _ handed: Double? = nil) -> JSON {
      ["id": "00000000-0000-0000-0000-00000000000\(id)", "kind": "page", "area": "student", "owner": owner, "title": "T\(id)",
        "state": state, "source": "s", "fixed": true, "due": due.map { $0 as Any } ?? NSNull(), "handed": handed.map { $0 as Any } ?? NSNull()]
    }
    let d: JSON = [
      "members": [["id": "a", "name": "Anna", "role": "student"], ["id": "b", "name": "Ben", "role": "student"]],
      "nodes": [row(1, "a", "open", now - 60), row(2, "b", "submitted", now - 60, now), row(3, "gone", "open", now - 60)],
    ]
    let teacher = Overview(d, me: "l", staff: true) { _ in UUID() }
    check(teacher.tasks.count == 1 && teacher.tasks[0].works.count == 2, "Ausgeschiedene zählen nicht")
    check(teacher.tasks[0].summary() == "1 von 2 abgegeben, 1 überfällig" && teacher.tasks[0].works[1].late, teacher.tasks[0].summary())
    let mine: JSON = ["nodes": [row(1, "a", "open", nil), row(2, "a", "submitted", now - 60), row(3, "a", "open", now + 600), row(4, "a", "returned", now - 60)]]
    let pupil = Overview(mine, me: "a", staff: false) { _ in UUID() }
    check(pupil.mine.map(\.title) == ["T4", "T3", "T1", "T2"] && pupil.badge == 3, "Überfällig, nach Frist, ohne, erledigt \(pupil.mine.map(\.title))")
    let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 59))!
    check(ShortDate.text(day.timeIntervalSince1970) == "Do., 31.12., 23:59", ShortDate.text(day.timeIntervalSince1970))
    check(Calendar.current.component(.hour, from: ShortDate.suggestion()) == 23, "Vorschlag 23:59")
  }

  @MainActor static func account(_ setup: School, _ login: String, _ role: String, _ start: String, _ pass: String) async throws -> String {
    _ = try await setup.call("createUser", ["login": login, "name": login.capitalized, "role": role, "password": start])
    let s = School()
    s.server = setup.server
    _ = try await s.call("login", ["login": login, "password": start])
    return (try await s.call("password", ["current": start, "password": pass])["user"] as! JSON).text("id")
  }
  static func id(_ x: UUID) -> String { x.uuidString.lowercased() }

  // A private notebook with one section of two pages.
  @MainActor static func lesson(_ m: Board) -> (book: UUID, section: UUID, pages: [UUID]) {
    let book = m.newNode(.book, "Zellen", in: nil)!
    let section = m.newNode(.section, "Zellkern", in: book)!
    var pages = [UUID]()
    for (i, name) in ["Aufbau", "Teilung"].enumerated() {
      var s = Sheet(name: name, paper: .portrait, items: [stroke("0000FF", 100 + CGFloat(i) * 100)])
      s.node = section
      pages.append(s.id)
      m.add(s)
    }
    // Without the blank page that comes with a new section.
    m.current = 0
    m.lib.pages.removeAll { $0.node == section && !pages.contains($0.id) }
    _ = m.open(pages[1])
    return (book, section, pages)
  }
  @MainActor static func open(_ s: School, _ m: Board, _ page: UUID) async throws {
    check(m.open(page), "Seite fehlt")
    try await s.load(m, page)
  }
  @MainActor static func server(_ s: School, _ page: UUID) async throws -> JSON {
    try await s.call("page", ["id": id(page)])
  }

  @MainActor static func daily(_ setup: School, _ first: String) async throws {
    pure()
    let c = try await setup.call("createCourse", ["title": "Biologie"]).text("id")
    let pass = UUID().uuidString
    var ids = [String: String]()
    for login in ["carl", "dora", "emil"] {
      ids[login] = try await account(setup, login, "student", first, pass)
      _ = try await setup.call("member", ["course": c, "user": ids[login]!, "add": true])
    }
    let mac = board()
    let part = lesson(mac)
    let teacher = try await connect(mac, "admin", first)
    teacher.cid = c
    try await sync(teacher, mac)
    check(teacher.modern == true, "Neuer Server erkannt")

    // What can be shared.
    mac.open(part.pages[1])
    let choices = mac.shareChoices(nil, account: teacher.account)
    check(choices.list.map(\.label) == ["Diese Seite · Teilung", "Abschnitt · Zellkern", "Ganzes Heft · Zellen"], "\(choices.list.map(\.label))")
    check(choices.selected == part.pages[1], "Diese Seite ist vorgewählt")
    mac.place = part.book
    check(mac.shareChoices(nil, account: teacher.account).selected == part.book, "Das Gewählte ist vorgewählt")
    let tree = mac.shareTree(account: teacher.account)
    check(tree.contains { $0.id == part.section } && !tree.contains { $0.id == teacher.heading(c, "prep") || $0.id == teacher.heading(c, "students") }, "Bereiche sind nicht teilbar")

    // A code for private content: one template only.
    let end = Int(Date.now.timeIntervalSince1970) + 600
    check(teacher.handout(mac, part.section) == nil, "Noch keine Vorlage")
    let template = try await teacher.template(mac, part.section)
    let again = try await teacher.template(mac, part.section)
    check(template == again && teacher.handout(mac, part.section) == template && template != part.section, "Nur eine Vorlage")
    check(mac.lib.nodes!.filter { $0.title == "Zellkern" }.count == 2, "Keine zweite Kopie")
    let made = try await teacher.call("setCode", ["id": id(template), "expires": end])
    let visitor = School()
    visitor.server = teacher.server
    let shown = try await visitor.call("openCode", ["code": made.text("code")])
    check(shown.rows("pages").count == 2, "Abschnitt mit Code \(shown.rows("pages").map { $0.text("title") })")
    let longer = try await teacher.call("setCode", ["id": id(template), "code": made.text("code"), "expires": end + 3600])
    check(longer.text("code") == made.text("code") && longer["expires"] as? Int == end + 3600, "Verlängert")
    try await sync(teacher, mac)
    check(teacher.details[c]!.rows("nodes").contains { $0.text("id") == id(template) && $0["shown"] as? Int == end + 3600 }, "Aktiver Code in der Kursliste")
    _ = try await teacher.call("endCode", ["id": id(template)])
    check((try? await visitor.call("openCode", ["code": made.text("code")])) == nil, "Code beendet")

    // Pupils have looked before. Only what comes afterwards is new, times count in seconds.
    var boards = [String: Board](), schools = [String: School]()
    for login in ["carl", "dora", "emil"] {
      boards[login] = board()
      schools[login] = try await connect(boards[login]!, login, pass)
    }
    try await Task.sleep(nanoseconds: 1_100_000_000)

    // Distribute with a due date, from the same template.
    let due = Int(Date.now.timeIntervalSince1970) + 3600
    let count = try await teacher.call("distribute", ["id": id(template), "all": true, "due": due])["count"] as? Int
    check(count == 6, "Verteilt \(count ?? -1)")
    try await sync(teacher, mac)
    var tasks = teacher.overview[c]!.tasks
    check(tasks.count == 2 && tasks.allSatisfy { $0.works.count == 3 && $0.due == Double(due) }, "Zwei Aufgaben mit Frist")
    check(tasks[0].summary() == "0 von 3 abgegeben", tasks[0].summary())
    let task = tasks.first { $0.title == "Aufbau" }!
    _ = try await teacher.call("setDue", ["id": task.id, "due": due + 60])
    try await sync(teacher, mac)
    check(teacher.overview[c]!.tasks.first { $0.id == task.id }?.due == Double(due + 60), "Frist geändert")

    // The pupil's list, new pages and seen.
    for login in ["carl", "dora", "emil"] { try await sync(schools[login]!, boards[login]!) }
    let (tablet, carl) = (boards["carl"]!, schools["carl"]!)
    let mine = carl.overview[c]!.mine
    check(mine.count == 2 && mine.allSatisfy { !$0.done && $0.due != nil } && carl.overview[c]!.badge == 2, "Meine Aufgaben")
    let aufbau = mine.first { $0.title == "Aufbau" }!.id
    let teilung = mine.first { $0.title == "Teilung" }!.id
    check(carl.news.contains(aufbau) && carl.news.contains(carl.heading(c, "student" + ids["carl"]!)), "Neu, auch am Ordner")
    try await open(carl, tablet, aufbau)
    try await sync(carl, tablet)
    check(carl.news.contains(aufbau), "Laden allein ist kein Ansehen")
    carl.opened(aufbau)
    check(!carl.news.contains(aufbau) && carl.news.contains(teilung), "Angesehen")
    try await sync(carl, tablet)
    check(carl.unseen.isEmpty, "Gemeldet")
    let fresh = try await carl.call("course", ["course": c]).rows("nodes")
    check(fresh.first { $0.text("id") == id(aufbau) }?["fresh"] == nil && fresh.first { $0.text("id") == id(teilung) }?["fresh"] as? Bool == true, "Server weiß es")

    // Submit, withdraw, submit again.
    for login in ["carl", "dora", "emil"] {
      let (m, s) = (boards[login]!, schools[login]!)
      let page = s.overview[c]!.mine.first { $0.title == "Aufbau" }!.id
      try await open(s, m, page)
      m.edit { $0.items.append(stroke("00AA00", 500)) }
      s.submit(m)
      try await settle(s)
      check(m.page.course?.state == "submitted" && m.error == nil, "Abgegeben \(s.notice)")
    }
    check(carl.work(aufbau)?.state == "submitted" && carl.work(aufbau)?.handed != nil && carl.overview[c]!.badge == 1, "Abgabe in der Liste")
    carl.withdraw(tablet)
    try await settle(carl)
    check(tablet.page.course?.state == "open" && !tablet.readOnly && carl.work(aufbau)?.handed == nil, "Zurückgezogen \(carl.notice)")
    tablet.edit { $0.items.append(stroke("00AA00", 560)) }
    carl.submit(tablet)
    try await settle(carl)
    check(tablet.page.course?.state == "submitted", "Erneut abgegeben")

    // Three corrections in a row.
    try await sync(teacher, mac)
    tasks = teacher.overview[c]!.tasks
    let graded = tasks.first { $0.id == task.id }!
    check(graded.waiting == 3 && graded.ready == 3 && graded.summary() == "3 von 3 abgegeben", graded.summary())
    check(teacher.overview[c]!.badge == 3 && teacher.news.contains(graded.works[0].id), "Neue Abgaben")
    let order = graded.works.map(\.id)
    check(teacher.submissions(order[0]).map(\.id) == order && graded.works.map(\.name) == ["Carl", "Dora", "Emil"], "Reihenfolge")
    var next: UUID? = order[0]
    var turns = 0
    while let page = next {
      try await open(teacher, mac, page)
      mac.edit { $0.items.append(stroke("FF0000", 650)) }
      if turns == 1 {
        // Leaving without closing keeps and sends the strokes.
        teacher.opened(page)
        mac.open(order[2])
        try await sync(teacher, mac)
        check((try await server(teacher, page))["correction"] is JSON, "Korrekturstriche gesendet")
        do {
          _ = try await schools["dora"]!.call("withdraw", ["id": id(page), "rev": (try await server(teacher, page))["page"].flatMap { ($0 as? JSON)?["rev"] }!])
          check(false, "Zurückziehen nach Korrekturbeginn")
        } catch { check(error.localizedDescription == "Die Korrektur hat schon begonnen.", error.localizedDescription) }
        try await open(teacher, mac, page)
      }
      var moved = false
      teacher.review(mac, "reviewed", "Gut") { moved = true }
      try await settle(teacher)
      check(moved && mac.error == nil, "Abgeschlossen \(teacher.notice)")
      let sent = try await server(teacher, page)
      check((sent["page"] as? JSON)?.text("state") == "reviewed" && sent["correction"] is JSON, "Korrektur beim Server")
      turns += 1
      next = teacher.nextWaiting(after: page)
      if turns == 1 { check(next == order[1], "Direkt zur nächsten") }
    }
    check(turns == 3 && teacher.overview[c]!.badge == 0, "Drei Korrekturen \(turns)")
    _ = try await teacher.call("setDue", ["id": task.id, "due": NSNull()])
    try await sync(teacher, mac)
    check(teacher.overview[c]!.tasks.first { $0.id == task.id }?.due == nil, "Frist entfernt")

    // Archive with unsent changes on both sides, then bring it back.
    try await sync(carl, tablet)
    try await open(carl, tablet, teilung)
    tablet.edit { $0.items.append(stroke("00AA00", 700)) }
    var own = Sheet(name: "Notiz", items: [stroke("000000", 80)])
    own.node = tablet.lib.nodes!.first { $0.course?.course == c && $0.course?.heading == true && $0.course?.owner != nil }!.id
    let prep = teacher.heading(c, "prep")
    var draft = Sheet(name: "Entwurf", paper: .portrait, items: [stroke("000000", 90)])
    draft.node = prep
    _ = try await setup.call("archiveCourse", ["course": c, "archived": true])
    let callback = (tablet.courseChanged, mac.courseChanged)
    (tablet.courseChanged, mac.courseChanged) = (nil, nil)
    tablet.add(own)
    mac.add(draft)
    (tablet.courseChanged, mac.courseChanged) = callback
    let before = (Set(tablet.lib.pages.map(\.id)), Set(mac.lib.pages.map(\.id)))
    for (s, m) in [(carl, tablet), (teacher, mac)] {
      try? await s.sync(m, all: true)
      try await s.sync(m, all: true)
      check(!s.active(c) && s.overview[c] == nil, "Nicht mehr gelistet")
    }
    try await carl.load(tablet, teilung)
    check(Set(tablet.lib.pages.map(\.id)) == before.0 && Set(mac.lib.pages.map(\.id)) == before.1, "Nichts gelöscht oder kopiert")
    // Teachers keep access on the server, so their page may still go out before the list is refreshed.
    check(tablet.lib.pages.first { $0.id == teilung }!.course != nil && mac.lib.pages.first { $0.id == draft.id }!.node == prep, "Heft bleibt")
    check(tablet.lib.pages.first { $0.id == own.id }!.course == nil && carl.dirty(tablet, tablet.lib.pages.first { $0.id == teilung }!), "Ungesendetes bleibt")
    _ = try await setup.call("archiveCourse", ["course": c, "archived": false])
    for (s, m) in [(carl, tablet), (teacher, mac)] {
      try await s.sync(m, all: true)
      try await s.sync(m, all: true)
    }
    check((try await server(carl, teilung))["content"].flatMap { ($0 as? [JSON])?.first }?.text("snapshot").isEmpty == false, "Strich nachgesendet")
    check(tablet.lib.pages.first { $0.id == own.id }?.course != nil && mac.lib.pages.first { $0.id == draft.id }?.course != nil, "Neue Seiten nachgesendet")
    check(Set(tablet.lib.pages.map(\.id)) == before.0 && Set(mac.lib.pages.map(\.id)) == before.1.union([own.id]), "Weiterhin keine Kopien")

    // A copy for the new school year and another teacher.
    let copy = try await setup.call("copyCourse", ["course": c, "title": "Biologie neu"]).text("id")
    teacher.cid = copy
    try await sync(teacher, mac)
    let copied = teacher.details[copy]!.rows("nodes")
    check(copied.contains { $0.text("title") == "Aufbau" && $0.text("area") == "prep" } && !copied.contains { $0.text("area") == "student" }, "Kurskopie ohne Personen")
    let kim = try await account(setup, "kim", "teacher", first, pass)
    _ = try await setup.call("coTeacher", ["course": c, "user": kim, "add": true])
    let other = board()
    let co = try await connect(other, "kim", pass)
    co.cid = c
    check(co.active(c) && !co.owns, "Weitere Lehrkraft ohne Eigentümerrechte")
    check((try? await co.call("renameCourse", ["course": c, "title": "X"])) == nil, "Umbenennen nur durch Eigentümer")
    teacher.cid = c
    check(teacher.owns, "Eigentümer")
    _ = try await setup.call("coTeacher", ["course": c, "user": kim, "add": false])
    try await sync(co, other)
    check(!co.active(c), "Wieder entfernt")

    // A forgotten password.
    let new = try await teacher.call("resetPupil", ["course": c, "user": ids["emil"]!])
    check(new.text("login") == "emil" && new.text("password").count >= 8, "Neues Startpasswort")
    let back = School()
    back.server = teacher.server
    check((try? await back.call("login", ["login": "emil", "password": pass])) == nil, "Altes gilt nicht mehr")
    check((try await back.call("login", ["login": "emil", "password": new.text("password")])["user"] as? JSON)?["reset"] as? Bool == true, "Muss geändert werden")
    print("Aufgaben, Teilen, Korrigieren am Stück, Archiv, Kopie und Zufallswahl OK")
  }

  // Against a server 0.18: recipients and codes work, the rest is recognised and hidden.
  @MainActor static func old(_ url: String, _ first: String) async throws {
    let setup = School()
    setup.server = url
    setup.user = try await setup.call("login", ["login": "admin", "password": first])["user"] as! JSON
    let c = try await setup.call("createCourse", ["title": "Physik"]).text("id")
    let pass = UUID().uuidString
    let pupil = try await account(setup, "frida", "student", first, pass)
    _ = try await setup.call("member", ["course": c, "user": pupil, "add": true])
    let mac = board()
    let part = lesson(mac)
    let teacher = try await connect(mac, "admin", first, url)
    teacher.cid = c
    check(teacher.modern == false, "Alter Server erkannt")
    let template = try await teacher.template(mac, part.section)
    let made = try await teacher.call("setCode", ["id": id(template), "expires": Int(Date.now.timeIntervalSince1970) + 600])
    check(try await teacher.call("code", ["id": id(template)]).text("code") == made.text("code"), "Code")
    check(try await teacher.call("distribute", ["id": id(template), "all": true])["count"] as? Int == 2, "Verteilen")
    try await sync(teacher, mac)
    check(teacher.details[c]!.rows("nodes").contains { $0["shown"] != nil }, "Aktive Codes")
    check(teacher.overview[c]!.tasks.count == 2, "Aufgaben ohne Frist")
    let tablet = board()
    let frida = try await connect(tablet, "frida", pass, url)
    check(frida.modern == false && frida.overview[c]!.mine.count == 2 && frida.overview[c]!.mine.allSatisfy { $0.due == nil }, "Liste ohne Frist")
    let page = frida.overview[c]!.mine[0].id
    frida.opened(page)
    try await open(frida, tablet, page)
    tablet.edit { $0.items.append(stroke("00AA00", 500)) }
    frida.submit(tablet)
    try await settle(frida)
    check(tablet.page.course?.state == "submitted" && tablet.error == nil, "Abgabe am alten Server")
    print("Server 0.18: Teilen, Code und Abgabe OK")
  }
}
