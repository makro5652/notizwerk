import SwiftUI

// Codes that are running, settings of the course and the random choice.
struct ActiveCodes: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  @State var codes = [String: String]()
  var rows: [JSON] { school.detail.rows("nodes").filter { $0["shown"] != nil } }
  var body: some View {
    let rows = rows
    VStack(alignment: .leading, spacing: 8) {
      Text("Aktive Codes").font(.title3.bold())
      if rows.isEmpty { Text("Zurzeit zeigt kein Code etwas. „Teilen“ erstellt einen.").foregroundStyle(.secondary) }
      ForEach(rows.map { $0.text("id") }, id: \.self) { id in
        let row = rows.first { $0.text("id") == id } ?? [:]
        let until = row["shown"] as? Double ?? 0
        HStack(spacing: 10) {
          VStack(alignment: .leading, spacing: 2) {
            Text(row.text("title")).fontWeight(.medium).lineLimit(1)
            Text(Self.left(until)).font(.caption).foregroundStyle(.secondary)
          }
          Spacer(minLength: 4)
          Text(codes[id] ?? "…").font(.body.monospaced().weight(.semibold)).textSelection(.enabled)
          Menu("Verlängern") {
            ForEach(CodeView.spans, id: \.0) { span in
              Button("Noch " + span.1) { extend(id, span.0) }
            }
          }.fixedSize().disabled(codes[id] == nil || !school.allows("codes"))
          Button("Beenden", role: .destructive) { change("endCode", ["id": id]) }
        }
      }
    }.task(id: rows.map { $0.text("id") }.joined()) {
      for r in rows {
        if let d = try? await school.call("code", ["id": r.text("id")]) { codes[r.text("id")] = d.text("code") }
      }
    }
  }
  static func left(_ until: Double, now: Date = .now) -> String {
    let minutes = max(0, Int((until - now.timeIntervalSince1970) / 60))
    if minutes < 100 { return "noch \(minutes) Min." }
    return minutes < 2880 ? "noch \(minutes / 60) Std." : "noch \(minutes / 1440) Tage"
  }
  func extend(_ id: String, _ minutes: Int) {
    guard let code = codes[id] else { return }
    change("setCode", ["id": id, "code": code, "expires": Int(Date.now.timeIntervalSince1970) + minutes * 60])
  }
  func change(_ op: String, _ args: JSON) {
    school.act {
      _ = try await school.call(op, args)
      try await school.sync(m)
    }
  }
}

struct CourseSettings: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  @State var title = ""
  @State var next = ""
  @State var teachers = [JSON]()
  @State var search = ""
  var course: JSON { school.detail["course"] as? JSON ?? [:] }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Kurs").font(.title3.bold())
      if school.modern != true {
        Text("Umbenennen, Archiv, Kopie und weitere Lehrkräfte brauchen einen neueren Kursserver.")
          .foregroundStyle(.secondary)
      } else {
        if school.owns {
          HStack {
            TextField("Kursname", text: $title).textFieldStyle(.roundedBorder).frame(maxWidth: 300)
            Button("Umbenennen") { rename() }
              .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || title == course.text("title"))
          }
        }
        HStack {
          TextField("Name für das neue Schuljahr", text: $next).textFieldStyle(.roundedBorder).frame(maxWidth: 300)
          Button("Für neues Schuljahr kopieren") { copy() }
            .disabled(next.trimmingCharacters(in: .whitespaces).isEmpty || !school.allows("courses"))
        }
        if !school.allows("courses") { NotIncluded() }
        Text("Kopiert Inhaltsbibliothek, Vorbereitung und Standardabschnitte, ohne Personen und Arbeiten.")
          .font(.caption).foregroundStyle(.secondary)
        if school.owns {
          others
          Button("Kurs archivieren …", role: .destructive) {
            m.question = Question(
              title: "„\(course.text("title"))“ archivieren? Lernende haben dann keinen Zugriff mehr, Codes enden. Hefte bleiben auf den Geräten, Zurückholen geht jederzeit.",
              button: "Archivieren"
            ) { archive() }
          }
        }
      }
    }.task(id: school.cid) {
      title = course.text("title")
      next = course.text("title") + " (neu)"
      if school.modern == true && school.owns { teachers = (try? await school.call("teachers").rows("teachers")) ?? [] }
    }
  }
  var others: some View {
    let members = Set(school.detail.rows("members").map { $0.text("id") })
    let owner = course.text("owner")
    let list = teachers.filter { t in
      t.text("id") != owner
        && (members.contains(t.text("id")) || !search.isEmpty && t.text("name").localizedStandardContains(search))
    }
    return VStack(alignment: .leading, spacing: 6) {
      Text("Weitere Lehrkräfte").font(.headline)
      TextField("Lehrkraft suchen", text: $search).textFieldStyle(.roundedBorder).frame(maxWidth: 300)
      ForEach(list.prefix(30).map { $0.text("id") }, id: \.self) { id in
        HStack {
          Text(list.first { $0.text("id") == id }?.text("name") ?? "")
          Spacer()
          Button(members.contains(id) ? "Entfernen" : "Aufnehmen") {
            run("coTeacher", ["course": school.cid, "user": id, "add": !members.contains(id)])
          }
        }.frame(maxWidth: 360)
      }
    }
  }
  func run(_ op: String, _ args: JSON) {
    school.act {
      _ = try await school.call(op, args)
      try await school.sync(m, all: true)
    }
  }
  func rename() {
    let (old, id) = (course.text("title"), school.cid)
    let new = title.trimmingCharacters(in: .whitespaces)
    school.act {
      _ = try await school.call("renameCourse", ["course": id, "title": new])
      // The notebook follows unless it was renamed by hand.
      if let n = school.book(m, id).flatMap(m.bookNode), n.title == "Kurs · " + old { m.renameNode(n.id, "Kurs · " + new) }
      try await school.sync(m, all: true)
    }
  }
  func copy() {
    let args: JSON = ["course": school.cid, "title": next.trimmingCharacters(in: .whitespaces)]
    school.act {
      let id = try await school.call("copyCourse", args).text("id")
      school.cid = id
      try await school.sync(m, all: true)
    }
  }
  func archive() {
    let id = school.cid
    school.act {
      // Everything unsent goes out first, an archived course takes nothing from pupils.
      try await school.push(m, force: true)
      _ = try await school.call("archiveCourse", ["course": id, "archived": true])
      try await school.sync(m, all: true)
    }
  }
}

struct ArchivedCourses: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  @State var list: [JSON]?
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Button("Archivierte Kurse …") {
        if list != nil { list = nil } else { school.run { list = try await load() } }
      }
      if let list {
        if list.isEmpty { Text("Keine.").foregroundStyle(.secondary) }
        ForEach(list.map { $0.text("id") }, id: \.self) { id in
          let c = list.first { $0.text("id") == id } ?? [:]
          Text(c.text("title")).lineLimit(2)
          if school.user.text("role") == "admin" || c.text("owner") == school.user.text("id") {
            Button("Zurückholen") {
              school.run {
                _ = try await school.call("archiveCourse", ["course": id, "archived": false])
                school.cid = id
                self.list = try await load()
                try await school.sync(m, all: true)
              }
            }
          }
        }
      }
    }
  }
  func load() async throws -> [JSON] { try await school.call("courses", ["archived": true]).rows("courses") }
}

struct RaffleView: View {
  @ObservedObject var school: School
  let done: () -> Void
  @State var drawn = Set<String>()
  @State var absent = Set<String>()
  @State var pick = ""
  @State var size = 4
  @State var groups = [[String]]()
  @State var saved = ""
  // Kept per course on this device. Absent counts for today only.
  var key: String { "NWZufall|" + school.account + school.cid }
  var today: String { String(Int(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)) }
  var students: [JSON] {
    school.detail.rows("members").filter { $0.text("role") == "student" && $0["disabled"] as? Int != 1 }
  }
  func name(_ id: String) -> String { students.first { $0.text("id") == id }?.text("name") ?? "" }
  var body: some View {
    let ids = students.map { $0.text("id") }
    let there = ids.filter { !absent.contains($0) }
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("Zufallswahl", systemImage: "dice").font(.title2.bold())
        Spacer()
        Button("Fertig") { done() }.keyboardShortcut(.cancelAction)
      }
      if school.courses.count > 1 {
        Picker("Kurs", selection: $school.cid) {
          ForEach(school.courses.map { $0.text("id") }, id: \.self) { id in
            Text(school.courses.first { $0.text("id") == id }?.text("title") ?? "").tag(id)
          }
        }
      }
      Text(pick.isEmpty ? "?" : name(pick)).font(.system(size: 46, weight: .bold)).lineLimit(2)
        .minimumScaleFactor(0.4).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 120)
        .background(teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
      HStack {
        Button("Ziehen") { draw(ids) }.buttonStyle(.borderedProminent).controlSize(.large).disabled(there.isEmpty)
        Button("Heute nicht da") {
          absent.insert(pick)
          drawn.remove(pick)
          draw(ids)
        }.disabled(pick.isEmpty)
        Spacer()
        Button("Zurücksetzen") {
          (drawn, absent, pick) = ([], [], "")
          store()
        }
      }
      Text("\(there.filter { drawn.contains($0) }.count) von \(there.count) waren dran"
        + (absent.isEmpty ? "" : " · heute nicht da: " + absent.map(name).sorted().joined(separator: ", ")))
        .font(.callout).foregroundStyle(.secondary)
      Divider()
      HStack {
        Stepper("Gruppengröße \(size)", value: $size, in: 2...10).fixedSize()
        Spacer()
        Button("Gruppen bilden") {
          groups = Raffle.groups(there, size: size)
          saved = ""
        }.disabled(there.isEmpty)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(groups.indices, id: \.self) { i in
            Text("Gruppe \(i + 1)").font(.headline)
            Text(groups[i].map(name).joined(separator: ", ")).fixedSize(horizontal: false, vertical: true)
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      if !groups.isEmpty {
        HStack {
          Text(saved).font(.callout).foregroundStyle(.secondary)
          Spacer()
          Button("Als Kursgruppen speichern") { save() }.disabled(!saved.isEmpty || school.busy)
        }
      }
    }.padding(20)
    #if os(macOS)
      .frame(width: 520, height: 640)
    #endif
      .onAppear(perform: restore)
      .onChange(of: school.cid) { _, _ in
        (pick, groups, saved) = ("", [], "")
        restore()
        school.act { try await school.refresh() }
      }
  }
  func restore() {
    let v = UserDefaults.standard.dictionary(forKey: key) ?? [:]
    drawn = Set(v["drawn"] as? [String] ?? [])
    absent = v["day"] as? String == today ? Set(v["absent"] as? [String] ?? []) : []
  }
  func store() {
    UserDefaults.standard.set(["drawn": Array(drawn), "absent": Array(absent), "day": today], forKey: key)
  }
  func draw(_ ids: [String]) {
    let result = Raffle.draw(ids, drawn: drawn, absent: absent)
    drawn = result.drawn
    pick = result.pick ?? ""
    store()
  }
  func save() {
    let (course, list) = (school.cid, groups)
    saved = "Wird gespeichert …"
    school.act {
      let taken = school.detail.rows("groups").map { $0.text("title") }
      for (title, members) in zip(Raffle.titles(list.count, taken: taken), list) {
        _ = try await school.call("saveGroup", ["course": course, "title": title, "members": members])
      }
      try await school.refresh()
      saved = "\(list.count) Gruppen gespeichert."
    }
  }
}
