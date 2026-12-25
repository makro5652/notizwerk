import CryptoKit
import PDFKit
import SwiftUI

extension School {
  var account: String { server + "|" + user.text("id") + "|" }
  func book(_ board: Board, _ course: String) -> String? {
    guard !user.isEmpty else { return nil }
    return board.lib.courseBooks?[account + course]
  }
  func courseID(_ board: Board) -> String? {
    courses.first { book(board, $0.text("id")) == board.page.book }?.text("id")
  }
  // Brings a deleted course book back, from the archive if it is still there.
  func openBook(_ board: Board, _ course: String) {
    guard let name = book(board, course) else { return }
    if board.bookNode(name) == nil {
      if let old = board.trashRoots.first(where: { root in
        board.archived(root.id).contains { $0.tag == name }
      }) {
        board.restoreNode(old.id)
      } else {
        board.lib.courseBooks?[account + course] = nil
        ensureBooks(board)
      }
    }
    if let name = book(board, course) { board.openBook(name) }
  }
  func ensureBooks(_ board: Board) {
    guard !user.isEmpty, !board.damaged, !board.copying else { return }
    board.adopt()
    var names = Set((board.lib.nodes ?? []).map(\.tag))
    var bindings = board.lib.courseBooks ?? [:]
    var added = false
    for course in courses {
      let key = account + course.text("id")
      if bindings[key] != nil { continue }  // Deleted course books stay deleted.
      let base = "Kurs · " + course.text("title")
      var name = base
      var n = 1
      while names.contains(name) || bindings.values.contains(name) {
        n += 1
        name = base + " (\(n))"
      }
      names.insert(name)
      bindings[key] = name
      var page = Sheet(book: name, name: "Kursnotizen", paper: .portrait)
      page.section = "Allgemein"
      board.lib.pages.append(page)
      added = true
    }
    if added {
      board.lib.courseBooks = bindings
      board.changed()
    }
  }

  func signature(_ page: Sheet) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    var page = page
    page.node = nil  // Moving a page does not change its content.
    return Data(SHA256.hash(data: try encoder.encode(page))).base64EncodedString()
  }

  func sharePage(_ board: Board, page: Sheet, old: PageShare? = nil) async throws {
    let course = old?.course ?? cid
    let section = old?.section ?? sid
    guard teacher, !user.isEmpty, page.assignment == nil, !section.isEmpty,
      book(board, course) == page.book, old == nil || old?.account == account
    else {
      throw SchoolError("Bitte eine eigene Seite im passenden Kursheft öffnen.")
    }
    let key = page.id.uuidString
    guard board.lib.sharedPages?[key] == old else {
      throw SchoolError("Diese Seite ist bereits verknüpft.")
    }
    let digest = try signature(page)
    if old?.signature == digest { return }
    var args: JSON = ["title": page.name, "section": section, "pages": try board.snapshots([page])]
    if let old {
      args["id"] = old.remote
      args["rev"] = old.rev
    }
    let root = board.root
    let response = try await call("linkPage", args)
    guard root == board.root, let rev = response["rev"] as? Int, !response.text("id").isEmpty else {
      throw SchoolError("Freigabe im Kurs prüfen.")
    }
    var links = board.lib.sharedPages ?? [:]
    links[key] = PageShare(
      account: account, course: course, section: section, remote: response.text("id"), rev: rev,
      signature: digest)
    board.lib.sharedPages = links
    board.changed()
  }

  func batch(_ m: Board, _ a: Assignment) -> [Sheet] {
    m.lib.pages.filter { $0.assignment?.batch == a.batch }.sorted {
      ($0.assignment?.index ?? 0) < ($1.assignment?.index ?? 0)
    }
  }
  func draftSignature(_ m: Board, _ a: Assignment) throws -> String {
    try batch(m, a).map { page in
      var copy = page
      copy.assignment?.rev = 0
      return try signature(copy)
    }.joined(separator: "|")
  }
  func sendDraft(_ m: Board, _ a: Assignment, submit: Bool, automatic: Bool = false) async throws {
    guard !teacher, a.user == user.text("id"), a.server == server else {
      throw SchoolError("Bitte Konto prüfen.")
    }
    let pages = batch(m, a)
    let digest = try draftSignature(m, a)
    let key = a.batch.uuidString
    if automatic && m.lib.autoDrafts?[key] == digest { return }
    let root = m.root
    guard pages.count == a.count,
      pages.enumerated().allSatisfy({ i, s in
        s.assignment?.index == i && s.assignment?.rev == a.rev
          && s.paper == (s.assignment?.landscape == true ? .landscape : .portrait)
          && m.printRects(s) == [CGRect(origin: .zero, size: s.paper.size)]
      })
    else {
      throw SchoolError(
        "Blätter unvollständig oder Papierformat geändert. Originalformat und Druckrahmen prüfen."
      )
    }
    m.save()
    let content: [JSON] = try zip(pages, m.snapshots(pages)).map { p, image in
      ["answer": p.assignment?.answer ?? "", "snapshot": image.text("image")]
    }
    let res = try await call(
      "save", ["id": a.job, "rev": a.rev, "submit": submit, "content": content])
    guard root == m.root else { return }
    if submit {
      m.lib.autoDrafts?[key] = nil
    } else if m.lib.autoDrafts?[key] != nil {
      m.lib.autoDrafts?[key] = digest
    }
    for i in m.lib.pages.indices where m.lib.pages[i].assignment?.batch == a.batch {
      m.lib.pages[i].assignment?.rev = res["rev"] as? Int ?? a.rev
    }
    m.save()
  }
  func sync(_ board: Board) async throws {
    guard !user.isEmpty, !board.damaged, !board.copying, !board.editingInline else { return }
    try await refresh()
    if !teacher {
      for page in board.lib.pages {
        guard let a = page.assignment, a.index == 0, a.server == server, a.user == user.text("id"),
          board.lib.autoDrafts?[a.batch.uuidString] != nil
        else { continue }
        try await sendDraft(board, a, submit: false, automatic: true)
      }
      return
    }
    let links = board.lib.sharedPages ?? [:]
    for (key, link) in links where link.account == account {
      guard let page = board.lib.pages.first(where: { $0.id.uuidString == key }),
        page.book == book(board, link.course),
        courses.contains(where: { $0.text("id") == link.course })
      else { continue }
      if link.course == cid && detail["live"] != nil
        && !detail.rows("live").contains(where: { $0.text("id") == link.remote })
      {
        board.lib.sharedPages?[key] = nil
        board.changed()
        continue
      }
      try await sharePage(board, page: page, old: link)
    }
  }

  func preview(_ data: JSON) throws -> PDFDocument {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let temp = Board(root: tmp)
    var copy = data
    if copy["job"] == nil {
      copy["job"] = ["title": data.text("title"), "rev": 0, "id": "preview"] as JSON
      copy["content"] = data.rows("pages").map { _ in JSON() }
    }
    try temp.receive(copy, server: server, user: user.text("id"), book: "Vorschau", section: "")
    return try temp.document(Array(temp.lib.pages.dropFirst()))
  }
}

extension SchoolView {
  var people: [JSON] { school.detail.rows("members").filter { $0.text("role") == "student" } }
  var selectedPerson: JSON? { people.first { $0.text("id") == pupil } }
  var navigation: some View {
    VStack(alignment: .leading, spacing: 9) {
      if school.teacher {
        TextField("Neuer Kurs", text: $courseName)
        Button("Kurs mit Heft anlegen") {
          school.run {
            let response = try await school.call("createCourse", ["title": courseName])
            school.cid = response.text("id")
            courseName = ""
            pupil = ""
            try await school.refresh()
          }
        }.disabled(courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      if school.book(m, school.cid) != nil {
        Button {
          school.openBook(m, school.cid)
          m.showSide = true
          show = false
        } label: {
          Label("Kursheft öffnen", systemImage: "book")
        }
        .buttonStyle(.borderedProminent)
      }
      if school.teacher && !school.cid.isEmpty {
        Divider()
        Text("Schülerhefte · \(people.count)").font(.headline)
        Button("Kursübersicht") { pupil = "" }
        ForEach(people.indices, id: \.self) { i in
          let person = people[i]
          Button {
            pupil = person.text("id")
          } label: {
            HStack {
              Image(systemName: "person.crop.circle")
              VStack(alignment: .leading) {
                Text(person.text("name"))
                Text(person.text("login")).font(.caption).foregroundStyle(.secondary)
              }
              Spacer()
              Text(
                String(
                  school.detail.rows("jobs").filter { $0.text("student") == person.text("id") }
                    .count))
            }.padding(5).background(
              Color.accentColor.opacity(pupil == person.text("id") ? 0.18 : 0),
              in: RoundedRectangle(cornerRadius: 6))
          }.buttonStyle(.plain)
        }
        if people.isEmpty {
          Text("Mitglieder über die Klassenverwaltung im Browser zuweisen.").font(.caption)
        }
      }
    }
  }

  func inspect(_ op: String, _ id: String) {
    school.run {
      let data = try await school.call(op, ["id": id, "material": id, "section": school.sid])
      let pdf = try school.preview(data)
      let notes = zip(
        data.rows("pages"),
        data.rows("content") + Array(repeating: JSON(), count: data.rows("pages").count)
      ).enumerated().compactMap { i, pair -> String? in
        let text = [pair.0.text("body"), pair.1.text("answer")].filter { !$0.isEmpty }.joined(
          separator: "\n")
        return text.isEmpty ? nil : "Blatt \(i+1) · " + text
      }
      previewNotes = (notes + [data.text("feedback")]).filter { !$0.isEmpty }.joined(
        separator: "\n\n")
      previewTitle = (data["job"] as? JSON)?.text("title") ?? data.text("title")
      reading = pdf
    }
  }
  var shared: some View {
    let pages = school.detail.rows("live").filter { $0.text("section") == school.sid }
    return VStack(alignment: .leading, spacing: 10) {
      Text("Geteilte Kursseiten").font(.title3.bold())
      if school.teacher {
        if school.book(m, school.cid) == m.page.book && m.page.assignment == nil {
          if m.lib.sharedPages?[m.page.id.uuidString] != nil {
            Label("Diese Seite wird synchronisiert", systemImage: "arrow.triangle.2.circlepath")
          } else {
            Button("„" + m.page.name + "“ fortlaufend teilen …") {
              target = "live"
              confirmation =
                "Alle sichtbaren Druckseiten und künftigen Änderungen mit dem gesamten Kurs teilen?"
            }
          }
        } else {
          Text("Öffne eine eigene Seite im Kursheft, um sie fortlaufend zu teilen.")
            .foregroundStyle(.secondary)
        }
      }
      ForEach(pages.indices, id: \.self) { i in
        let page = pages[i]
        HStack {
          Text(page.text("title"))
          Spacer()
          Button("Lesen") { inspect("readPage", page.text("id")) }
          if school.teacher {
            Button("Freigabe beenden") {
              school.run {
                _ = try await school.call(
                  "unlinkPage", ["id": page.text("id"), "section": school.sid])
                m.lib.sharedPages = m.lib.sharedPages?.filter { $0.value.remote != page.text("id") }
                m.changed()
                try await school.refresh()
              }
            }
          }
        }
      }
      if !school.teacher {
        Text("Material zum Lesen").font(.headline)
        let list = school.detail.rows("materials").filter { $0.text("section") == school.sid }
        ForEach(list.indices, id: \.self) { i in
          Button(list[i].text("title")) { inspect("material", list[i].text("id")) }
        }
        Divider()
        Text("Eigene Seite · automatisch für dich und deine Lehrkräfte synchronisiert").font(
          .headline)
        HStack {
          TextField("Seitentitel", text: $noteName)
          Button("Anlegen") {
            school.run {
              let result = try await school.call(
                "note", ["section": school.sid, "title": noteName])
              noteName = ""
              try await school.refresh()
              try await loadJob(result.text("id"), automatic: true)
            }
          }.disabled(noteName.isEmpty)
        }
      }
    }
  }
  func loadJob(_ id: String, automatic: Bool = false) async throws {
    let data = try await school.call("job", ["id": id])
    let job = data["job"] as? JSON ?? [:]
    let section = sections.first { $0.text("id") == job.text("section") }?.text("title") ?? ""
    guard let book = school.book(m, job.text("course")) else {
      throw SchoolError("Kursheft fehlt.")
    }
    try m.receive(
      data, server: school.server, user: school.user.text("id"), book: book, section: section)
    if automatic, let a = m.page.assignment {
      var drafts = m.lib.autoDrafts ?? [:]
      drafts[a.batch.uuidString] = try school.draftSignature(m, a)
      m.lib.autoDrafts = drafts
      m.changed()
    }
    show = false
  }
}
