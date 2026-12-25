import SwiftUI

// Strip above a course page: who sees it, state of the work, answer, feedback.
struct CourseBar: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  @State var withdrawing = false
  @State var answering = false
  @State var feedback = ""
  @State var copies = false
  @State var submitting = false
  var body: some View {
    if let c = m.page.course {
      let online = c.tag.account == school.account && !school.user.isEmpty && school.active(c.tag.course)
      let work = c.tag.area == "student" && online ? school.work(m.page.id) : nil
      VStack(alignment: .leading, spacing: 6) {
        if c.tag.staff && c.tag.area == "student" && online { flow }
        HStack(spacing: 12) {
          Label(caption(c), systemImage: symbol(c)).font(.callout.weight(.medium)).lineLimit(1)
          if c.stale {
            Label("Korrektur bezieht sich auf älteren Stand", systemImage: "clock.badge.exclamationmark")
              .font(.caption).foregroundStyle(.orange)
          }
          if let work, work.due != nil, !c.tag.staff { work.label.font(.callout).lineLimit(1) }
          if let work, c.tag.staff, work.due != nil {
            Text("Fällig " + ShortDate.text(work.due!) + (work.late ? " · verspätet" : ""))
              .font(.caption).foregroundStyle(work.late || work.overdue() ? Color.red : Color.secondary).lineLimit(1)
          }
          Spacer(minLength: 0)
          if !school.user.isEmpty && c.tag.account == school.account && !school.active(c.tag.course) {
            Text("Kurs archiviert · wird nicht abgeglichen").font(.caption).foregroundStyle(.secondary)
          } else if !online {
            Text("Nicht verbunden").font(.caption).foregroundStyle(.secondary)
          } else if c.loaded == nil && !c.original {
            ProgressView().controlSize(.small)
            Text("Wird geladen …").font(.caption)
          }
          if c.tag.staff && c.tag.area != "student" {
            if online { CopiesButton(m: m, school: school, source: m.page.id) }
          } else if c.tag.area == "student" {
            if !c.answers.joined().isEmpty || (!c.tag.staff && c.editable) {
              Button("Antwort") { answering.toggle() }.popover(isPresented: $answering) { answers(c) }
            }
            if c.tag.staff && c.state == "submitted" && online {
              Button("Rückmeldung …") {
                feedback = c.feedback
                copies = true
              }.buttonStyle(.borderedProminent).popover(isPresented: $copies) { review }
            }
            if !c.tag.staff && c.state == "submitted" && online && school.modern == true {
              Button("Abgabe zurückziehen …") { withdrawing = true }
                .confirmationDialog(
                  "Abgabe zurückziehen? Du kannst danach weiterarbeiten und musst neu abgeben.",
                  isPresented: $withdrawing, titleVisibility: .visible
                ) {
                  Button("Zurückziehen") { school.withdraw(m) }
                  Button("Abbrechen", role: .cancel) {}
                }
            }
            if !c.tag.staff && c.editable && online {
              Button("Abgeben …") { submitting = true }.buttonStyle(.borderedProminent)
                .confirmationDialog(
                  "Seite abgeben? Bis zur Rückgabe lässt sie sich nicht mehr ändern.",
                  isPresented: $submitting, titleVisibility: .visible
                ) {
                  Button("Abgeben") { school.submit(m) }
                  Button("Abbrechen", role: .cancel) {}
                }
            }
          }
          if !c.editable && c.loaded != nil {
            Button("Kopie anlegen") { m.copyCourse(m.page) }
          }
        }
        let body = c.bodies.filter { !$0.isEmpty }.joined(separator: "\n")
        if !body.isEmpty { Text(body).font(.callout).lineLimit(3).help(body).textSelection(.enabled) }
        if !c.feedback.isEmpty && !c.tag.staff {
          Text("Rückmeldung: " + c.feedback).font(.callout).foregroundStyle(teal).textSelection(.enabled)
        }
      }.padding(.horizontal, 16).padding(.vertical, 8).background(teal.opacity(0.09))
    }
  }
  // Through all submissions of the same task.
  @ViewBuilder var flow: some View {
    let list = school.submissions(m.page.id)
    if let i = list.firstIndex(where: { $0.id == m.page.id }) {
      HStack(spacing: 12) {
        Button { go(list[i - 1].id) } label: { Label("Vorige Abgabe", systemImage: "chevron.left") }
          .disabled(i == 0)
        Text("\(i + 1) von \(list.count)").monospacedDigit().font(.callout.bold())
        Button { go(list[i + 1].id) } label: {
          HStack { Text("Nächste Abgabe"); Image(systemName: "chevron.right") }
        }.disabled(i == list.count - 1)
        Spacer(minLength: 0)
      }
    }
  }
  // The strokes of this page stay in the library and go out with the sync that follows.
  func go(_ id: UUID) {
    m.finishInline()
    guard m.open(id) else { return }
    school.act { try await school.sync(m) }
  }
  func caption(_ c: CoursePage) -> String {
    switch c.tag.area {
    case "library":
      return c.tag.staff
        ? "Für den ganzen Kurs sichtbar" + (c.original ? "" : " · nur lesen") : "Inhaltsbibliothek · nur lesen"
    case "prep": return "Nur für Lehrkräfte sichtbar" + (c.original ? "" : " · nur lesen")
    default:
      let place = m.outline.chain(m.page.node).first { $0.course?.heading == true && $0.course?.owner != nil }
      return c.tag.staff ? (place?.title ?? "Schülerheft") + " · " + c.stateName + " · Korrektur" : c.stateName
    }
  }
  func symbol(_ c: CoursePage) -> String {
    c.tag.area == "library" ? "eye" : c.tag.area == "prep" ? "lock" : c.tag.staff ? "pencil.and.outline" : "person"
  }
  func answers(_ c: CoursePage) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      let count = max(1, c.bodies.count, c.answers.count)
      ForEach(0..<count, id: \.self) { i in
        if count > 1 { Text("Blatt \(i + 1)").font(.caption.bold()) }
        if c.tag.staff || !c.editable {
          Text(c.answers.indices.contains(i) ? c.answers[i] : "").textSelection(.enabled)
        } else {
          TextField("Antwort", text: answer(i, count), axis: .vertical).lineLimit(3...10)
            .textFieldStyle(.roundedBorder)
        }
      }
    }.padding().frame(width: 360)
  }
  func answer(_ i: Int, _ count: Int) -> Binding<String> {
    Binding(
      get: {
        let list = m.page.course?.answers ?? []
        return list.indices.contains(i) ? list[i] : ""
      },
      set: { v in
        var list = m.page.course?.answers ?? []
        while list.count < count { list.append("") }
        list[i] = v
        m.page.course?.answers = list
        m.changed()
      })
  }
  var review: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Rückmeldung").font(.headline)
      TextField("Text für die Schülerin oder den Schüler", text: $feedback, axis: .vertical)
        .lineLimit(4...10).textFieldStyle(.roundedBorder)
      Menu("Textbausteine") {
        ForEach(school.snippets, id: \.self) { s in
          Button(String(s.prefix(60))) { feedback += (feedback.isEmpty ? "" : " ") + s }
        }
        if !school.snippets.isEmpty { Divider() }
        let text = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        Button("Diesen Text als Baustein speichern") {
          school.snippets = school.snippets.filter { $0 != text } + [text]
        }.disabled(text.isEmpty)
        if !school.snippets.isEmpty {
          Menu("Baustein löschen") {
            ForEach(school.snippets, id: \.self) { s in
              Button(String(s.prefix(60)), role: .destructive) { school.snippets.removeAll { $0 == s } }
            }
          }
        }
      }.fixedSize()
      HStack {
        Button("Überarbeiten lassen") { close("returned") }
        Button("Korrektur abschließen") { close("reviewed") }.buttonStyle(.borderedProminent)
      }
    }.padding().frame(width: 400)
  }
  func close(_ state: String) {
    copies = false
    let id = m.page.id
    school.review(m, state, feedback) {
      // On to the next one that waits.
      if m.page.id == id, let next = school.nextWaiting(after: id) { go(next) }
    }
  }
}

// Shows who received a template and how far the work is.
struct CopiesButton: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  let source: UUID
  @State var open = false
  @State var group = ""
  var body: some View {
    let all = rows
    if !all.isEmpty {
      let ready = all.filter { ["submitted", "reviewed"].contains($0.text("state")) }.count
      Button("Abgegeben \(ready) / \(all.count)") { open.toggle() }.popover(isPresented: $open) {
        VStack(alignment: .leading, spacing: 10) {
          let groups = school.detail.rows("groups")
          if !groups.isEmpty {
            Picker("Gruppe", selection: $group) {
              Text("Alle").tag("")
              ForEach(groups.map { $0.text("id") }, id: \.self) { id in
                Text(groups.first { $0.text("id") == id }?.text("title") ?? "").tag(id)
              }
            }
          }
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
              ForEach(shown(all), id: \.id) { row in
                Button {
                  open = false
                  m.open(row.id)
                } label: {
                  HStack {
                    Text(row.name).fontWeight(.medium)
                    Text(row.title).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Text(row.state).foregroundStyle(.secondary)
                  }.contentShape(Rectangle())
                }.buttonStyle(.plain)
              }
            }
          }.frame(height: min(320, CGFloat(all.count) * 28 + 10))
        }.padding().frame(width: 420)
      }
    }
  }
  var rows: [JSON] {
    let o = m.outline
    let inside = Set(
      ([source] + o.branch(source).map(\.id) + o.treePages(source).map { m.lib.pages[$0].id }).map {
        $0.uuidString.lowercased()
      })
    return school.detail.rows("nodes").filter {
      $0.text("kind") == "page" && inside.contains($0.text("source"))
    }
  }
  func shown(_ all: [JSON]) -> [(id: UUID, name: String, title: String, state: String)] {
    let members = school.detail.rows("groups").first { $0.text("id") == group }?["members"] as? [String]
    let names = school.detail.rows("members")
    return all.compactMap { r in
      guard let id = UUID(uuidString: r.text("id")),
        let name = names.first(where: { $0.text("id") == r.text("owner") })?.text("name"),
        members?.contains(r.text("owner")) != false
      else { return nil }
      let state = CoursePage(
        tag: CourseTag(account: "", course: "", staff: true), state: r.text("state")).stateName
      return (id, name, r.text("title"), state)
    }.sorted { $0.name < $1.name }
  }
}

// Shows a page, section or folder to everybody who knows its code, until a set time.
struct CodeView: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  let source: UUID
  let done: () -> Void
  var embedded = false
  @State var working = false
  @State var active: (code: String, until: Date)?
  @State var code = ""
  @State var minutes = 45
  @State var until = Date.now.addingTimeInterval(86400)
  @State var problem = ""
  static let spans = [(45, "45 Minuten"), (90, "90 Minuten"), (1440, "1 Tag"), (10080, "1 Woche"), (40320, "4 Wochen")]
  var isPrivate: Bool {
    m.courseTag(source) == nil && m.lib.pages.first { $0.id == source }?.course == nil
  }
  // What the code belongs to. Private content has none before its first code or distribution.
  var target: UUID? { isPrivate ? school.handout(m, source) : source }
  var sent: UUID? {
    target.flatMap { id in
      m.lib.pages.first { $0.id == id }?.course != nil || m.isCourseNode(id) ? id : nil
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if !embedded { Text("„\(m.title(of: source) ?? "Seite")“ mit Code zeigen").font(.title2.bold()) }
      if let active {
        let address = school.server + "/code"
        HStack(alignment: .top, spacing: 18) {
          if let picture = BookSyncer.code(address + "#" + (active.code.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")) {
            Image(decorative: picture, scale: 1).interpolation(.none).resizable().frame(width: 150, height: 150)
              .accessibilityLabel("QR-Code, öffnet die Seite direkt")
          }
          VStack(alignment: .leading, spacing: 8) {
            Text(active.code).font(.system(size: active.code.count > 12 ? 18 : 30, weight: .semibold, design: .monospaced))
              .fixedSize(horizontal: false, vertical: true)
            Text("Eingeben unter " + address).font(.callout).textSelection(.enabled)
            Text("Gilt bis " + ShortDate.text(active.until.timeIntervalSince1970)).font(.callout)
            Button("Code beenden", role: .destructive) {
              act {
                guard let id = target else { return }
                _ = try await school.call("endCode", ["id": id.uuidString.lowercased()])
                self.active = nil
              }
            }
          }
        }
        Divider()
      }
      Text(
        m.lib.pages.contains { $0.id == source }
          ? "Wer den Code kennt, kann diese Seite ohne Konto ansehen."
          : "Wer den Code kennt, kann alles hierin ohne Konto ansehen, auch später Ergänztes.")
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      TextField("Eigener Code ab 8 Zeichen, leer = zufällig", text: $code).textFieldStyle(.roundedBorder)
      Picker("Gültig", selection: $minutes) {
        ForEach(Self.spans, id: \.0) { Text($0.1).tag($0.0) }
        Text("Bis zu einem Zeitpunkt …").tag(0)
      }
      if minutes == 0 {
        DatePicker("Gültig bis", selection: $until, in: Date.now...Date.now.addingTimeInterval(365 * 86400))
      }
      if !problem.isEmpty { Text(problem).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
      HStack {
        Spacer()
        Button("Fertig", role: .cancel) { done() }.keyboardShortcut(.cancelAction)
        Button(active == nil ? "Code erstellen" : "Ändern") {
          act {
            // A running code keeps its template, otherwise one is made or reused.
            let shown = active == nil ? nil : target
            let id: UUID
            if let shown { id = shown } else { id = try await school.template(m, source) }
            var args: JSON = [
              "id": id.uuidString.lowercased(),
              "expires": Int((minutes == 0 ? until : .now.addingTimeInterval(Double(minutes) * 60)).timeIntervalSince1970),
            ]
            if !code.isEmpty { args["code"] = code }
            show(try await school.call("setCode", args))
          }
        }.buttonStyle(.borderedProminent)
      }
    }.padding(24).frame(width: 520).disabled(school.busy || working)
      .task {
        guard let id = sent else { return }
        act { show(try await school.call("code", ["id": id.uuidString.lowercased()])) }
      }
  }
  func show(_ d: JSON) {
    active = (d["expires"] as? Double).map { (d.text("code"), Date(timeIntervalSince1970: $0)) }
    if let active { code = active.code }
  }
  // One step at a time, and never next to a running sync.
  func act(_ step: @escaping @MainActor () async throws -> Void) {
    guard !working else { return }
    working = true
    school.act {
      defer { working = false }
      problem = ""
      do { try await step() } catch { problem = error.localizedDescription }
    }
  }
}

struct DistributeView: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  let source: UUID
  let done: () -> Void
  var embedded = false
  @State var dated = false
  @State var due = ShortDate.suggestion()
  @State var everyone = false
  @State var groups = Set<String>()
  @State var people = Set<String>()
  @State var search = ""
  @State var section = ""
  @State var fresh = false
  @State var plan: JSON?
  @State var template: UUID?
  var isPage: Bool { m.lib.pages.contains { $0.id == source } }
  var isPrivate: Bool {
    m.courseTag(source) == nil && m.lib.pages.first { $0.id == source }?.course == nil
  }
  var body: some View {
    let students = school.detail.rows("members").filter {
      $0.text("role") == "student" && $0["disabled"] as? Int != 1
    }
    let standards = school.detail["standards"] as? [String] ?? []
    VStack(alignment: .leading, spacing: 14) {
      if !embedded { Text("„\(m.title(of: source) ?? "Seite")“ verteilen").font(.title2.bold()) }
      if let plan {
        let count = plan["count"] as? Int ?? 0
        let names = plan.rows("recipients").map { $0.text("name") }
        Text(count == 0 ? "Alle haben diese Seiten schon." : "\(count) neue \(count == 1 ? "Kopie" : "Kopien") für \(names.count) Personen")
          .font(.headline)
        ScrollView { Text(names.joined(separator: ", ")).frame(maxWidth: .infinity, alignment: .leading) }
          .frame(maxHeight: 160)
        if dated && school.modern == true { Text("Frist: " + ShortDate.text(due.timeIntervalSince1970)) }
        Text("Vorhandene Kopien bleiben unverändert.").foregroundStyle(.secondary)
        if let blocked = plan["blocked"] as? [String], !blocked.isEmpty {
          Label(
            "Links ohne Freigabe in: " + blocked.joined(separator: ", "),
            systemImage: "exclamationmark.triangle"
          ).foregroundStyle(.orange)
        }
      } else {
        if school.courses.count > 1 && isPrivate && !embedded {
          Picker("Kurs", selection: $school.cid) {
            ForEach(school.courses.map { $0.text("id") }, id: \.self) { id in
              Text(school.courses.first { $0.text("id") == id }?.text("title") ?? "").tag(id)
            }
          }
        }
        ScrollView {
          VStack(alignment: .leading, spacing: 8) {
            Toggle("Alle im Kurs", isOn: $everyone)
            let list = school.detail.rows("groups")
            if !list.isEmpty { Text("Gruppen").font(.headline) }
            ForEach(list.map { $0.text("id") }, id: \.self) { id in
              Toggle(list.first { $0.text("id") == id }?.text("title") ?? "", isOn: member($groups, id))
            }
            Text("Einzelne Personen").font(.headline)
            if students.count > 8 { TextField("Namen suchen", text: $search).textFieldStyle(.roundedBorder) }
            ForEach(students.filter { search.isEmpty || $0.text("name").localizedStandardContains(search) }.map { $0.text("id") }, id: \.self) { id in
              Toggle(students.first { $0.text("id") == id }?.text("name") ?? "", isOn: member($people, id))
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: 230)
        if isPage {
          HStack {
            Text("Zielabschnitt")
            TextField("Zielabschnitt", text: $section).textFieldStyle(.roundedBorder)
            Menu("Auswählen") { ForEach(standards, id: \.self) { s in Button(s) { section = s } } }.fixedSize()
          }
        } else {
          Text("Die Gliederung wird oben im Schülerheft mit angelegt.").foregroundStyle(.secondary)
        }
        if school.modern == true {
          HStack {
            Toggle("Frist", isOn: $dated).fixedSize()
            if dated { DatePicker("Frist", selection: $due, in: Date.now...).labelsHidden() }
          }
        } else if school.modern == false {
          Text("Der Kursserver ist zu alt für Fristen. Verteilen geht ohne Frist.").foregroundStyle(.secondary)
        }
        Toggle("Als neue Fassung verteilen, auch wenn schon eine Kopie da ist", isOn: $fresh)
        if isPrivate && !embedded {
          Text("Eine Vorlage wird in „Vorbereitung“ abgelegt. Alle Lehrkräfte des Kurses sehen sie.")
            .foregroundStyle(.secondary)
        }
      }
      if !school.notice.isEmpty { Text(school.notice).foregroundStyle(.orange) }
      HStack {
        Spacer()
        Button(plan?["count"] as? Int == 0 ? "Schließen" : "Abbrechen", role: .cancel) { done() }
          .keyboardShortcut(.cancelAction)
        if plan == nil {
          Button("Weiter") { prepare() }.buttonStyle(.borderedProminent)
            .disabled(!everyone && groups.isEmpty && people.isEmpty || isPage && section.isEmpty)
        } else if plan?["count"] as? Int != 0 {
          Button("Verteilen") { send() }.buttonStyle(.borderedProminent)
        }
      }
    }.padding(24).frame(width: 520).disabled(school.busy)
      .onAppear {
        school.notice = ""
        section = standards.first ?? "Allgemein"
      }
      .onChange(of: school.cid) { _, _ in
        groups = []
        people = []
        section = (school.detail["standards"] as? [String])?.first ?? "Allgemein"
      }
  }
  func member(_ set: Binding<Set<String>>, _ id: String) -> Binding<Bool> {
    Binding(
      get: { set.wrappedValue.contains(id) },
      set: { if $0 { set.wrappedValue.insert(id) } else { set.wrappedValue.remove(id) } })
  }
  func arguments(_ id: UUID) -> JSON {
    var args: JSON = [
      "id": id.uuidString.lowercased(), "all": everyone, "groups": Array(groups),
      "users": Array(people), "fresh": fresh,
    ]
    if isPage { args["section"] = section }
    if dated && school.modern == true { args["due"] = Int(due.timeIntervalSince1970) }
    return args
  }
  func prepare() {
    school.run {
      let id: UUID
      if let template { id = template } else { id = try await school.template(m, source) }
      template = id
      var args = arguments(id)
      args["check"] = true
      plan = try await school.call("distribute", args)
    }
  }
  func send() {
    guard let template else { return }
    school.run {
      let result = try await school.call("distribute", arguments(template))
      try await school.sync(m)
      m.notice = "\(result["count"] as? Int ?? 0) Kopien verteilt"
      done()
    }
  }
}

// Sign in, choose a course, manage groups, default sections and the bin.
// Finds pupils of the whole school, adds them to the course and makes new accounts.
struct PupilView: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  @State var all = [JSON]()
  @State var search = ""
  @State var grade = ""
  @State var creating = false
  @State var name = ""
  @State var newGrade = ""
  @State var made: JSON?
  @State var twin = false
  @State var secret: JSON?
  @FocusState var typing: Bool
  static let most = 50
  var members: Set<String> { Set(school.detail.rows("members").map { $0.text("id") }) }
  var body: some View {
    let members = members
    let hits = School.find(all, members, search, grade)
    let open = hits.filter { !members.contains($0.text("id")) && $0["disabled"] as? Int != 1 }.map { $0.text("id") }
    let grades = Set(all.map { $0.text("class") }).subtracting([""]).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty || !grade.isEmpty
    VStack(alignment: .leading, spacing: 10) {
      Text("Schülerinnen und Schüler · \(all.filter { members.contains($0.text("id")) }.count)").font(.title3.bold())
      HStack {
        TextField("Name, Benutzername oder Klasse suchen", text: $search).textFieldStyle(.roundedBorder).focused($typing)
        if !grades.isEmpty {
          Picker("Klasse", selection: $grade) {
            Text("Alle Klassen").tag("")
            ForEach(grades, id: \.self) { Text($0).tag($0) }
          }.labelsHidden().fixedSize()
        }
        Button("Neues Konto …") {
          name = hits.isEmpty ? search : ""
          newGrade = grade
          made = nil
          twin = false
          creating = true
        }
      }
      if creating { account }
      if let secret {
        VStack(alignment: .leading, spacing: 6) {
          Text("Neues Startpasswort für \(secret.text("name"))").fontWeight(.medium)
          Text("Benutzername: \(secret.text("login"))\nStartpasswort: \(secret.text("password"))")
            .font(.body.monospaced()).textSelection(.enabled)
          Text("Es erscheint nur jetzt. Es wird beim ersten Anmelden im Browser geändert.").foregroundStyle(.secondary)
          Button("Fertig") { self.secret = nil }
        }.padding(14).background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
      }
      if searching && open.count > 1 {
        HStack {
          Text("\(hits.count) Treffer").foregroundStyle(.secondary)
          Spacer()
          Button("Alle \(open.count) hinzufügen") {
            if open.count > 40 {
              m.question = Question(title: "\(open.count) Personen in den Kurs aufnehmen?", button: "Hinzufügen") { member(open, true) }
            } else {
              member(open, true)
            }
          }.buttonStyle(.borderedProminent)
        }
      }
      LazyVStack(alignment: .leading, spacing: 6) {
        ForEach(hits.prefix(Self.most).map { $0.text("id") }, id: \.self) { id in
          let u = hits.first { $0.text("id") == id } ?? [:]
          let off = u["disabled"] as? Int == 1
          HStack {
            VStack(alignment: .leading) {
              Text(u.text("name")).fontWeight(.medium)
              Text([u.text("class"), u.text("login"), off ? "gesperrt" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if members.contains(id) {
              if school.modern == true && !off { Button("Neues Passwort …") { reset(id, u.text("name")) } }
              Button("Entfernen") { member([id], false) }
            } else if !off {
              Button("Hinzufügen") { member([id], true) }
            }
          }
        }
      }
      if hits.count > Self.most {
        Text("\(Self.most) von \(hits.count) angezeigt. Suche eingrenzen, um weitere zu sehen.").foregroundStyle(.secondary)
      } else if hits.isEmpty {
        Text(searching ? "Niemand gefunden." : "Noch niemand im Kurs. Namen oder Klasse suchen.").foregroundStyle(.secondary)
      }
      Text("Ganze Klassenlisten aus Excel fügst du im Browser mit „Liste einfügen …“ ein.").font(.caption).foregroundStyle(.secondary)
    }.task { school.run { try await load() } }
  }
  var account: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let made, made["known"] == nil {
        Text("\(made.text("name")) ist jetzt im Kurs.").fontWeight(.medium)
        Text("Benutzername: \(made.text("login"))\nStartpasswort: \(made.text("password"))")
          .font(.body.monospaced()).textSelection(.enabled)
        Text("Das Startpasswort erscheint nur jetzt. Es wird beim ersten Anmelden im Browser geändert.").foregroundStyle(.secondary)
        Button("Fertig") {
          creating = false
          search = ""
          typing = true
        }
      } else {
        HStack {
          TextField("Vor- und Nachname", text: $name)
          TextField("Klasse", text: $newGrade).frame(width: 90)
        }.textFieldStyle(.roundedBorder)
        if twin, let made {
          Text(
            "Diesen Namen gibt es schon (\(made.text("class").isEmpty ? "ohne Klasse" : made.text("class")))."
              + (made["unclear"] == nil ? " Das vorhandene Konto ist jetzt im Kurs." : "")
          ).foregroundStyle(.orange)
        }
        HStack {
          Button(twin ? "Schließen" : "Abbrechen") { creating = false }
          Button(twin ? "Trotzdem weiteres Konto anlegen" : "Konto anlegen") { create() }.buttonStyle(.borderedProminent)
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
      }
    }.padding(14).background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
      .onChange(of: name) { _, _ in twin = false }
      .onChange(of: newGrade) { _, _ in twin = false }
  }
  func reset(_ id: String, _ name: String) {
    let course = school.cid
    m.question = Question(
      title: "Neues Startpasswort für \(name)? Das alte gilt dann nicht mehr, und das Konto wird überall abgemeldet.",
      button: "Passwort zurücksetzen"
    ) {
      school.run { secret = try await school.call("resetPupil", ["course": course, "user": id]) }
    }
  }
  func load() async throws {
    all = try await school.call("users").rows("users").filter { $0.text("role") == "student" }
  }
  func member(_ ids: [String], _ add: Bool) {
    school.run {
      for start in stride(from: 0, to: ids.count, by: 500) {
        _ = try await school.call("member", ["course": school.cid, "users": Array(ids[start..<min(start + 500, ids.count)]), "add": add])
      }
      try await school.sync(m)
      typing = true
    }
  }
  func create() {
    school.run {
      let answer = try await school.call(
        "createUsers", ["course": school.cid, "list": [["name": name, "class": newGrade]], "again": twin])
      made = answer.rows("list").first
      twin = made?["known"] != nil
      try await load()
      try await school.sync(m)
    }
  }
}

struct SchoolView: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  @Binding var show: Bool
  @State var courseName = ""
  @State var login = ""
  @State var password = ""
  @State var group: JSON?
  @State var titles: String?
  @State var sheet: CourseSheet?
  @State var before: UUID?
  @AppStorage("NWAngemeldetBleiben") var stay = true
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Label("Kursnotizbücher", systemImage: "person.3.fill").font(.title2.bold())
        Spacer()
        if !school.user.isEmpty {
          Text(school.syncStatus).font(.caption).foregroundStyle(.secondary)
          Text(school.user.text("name"))
          Button("Aktualisieren") { school.run { try await school.sync(m, all: true) } }
          Button("Abmelden") {
            school.run {
              let device = school.device
              defer {
                school.reset()
                school.session.invalidateAndCancel()
                school.session = URLSession(
                  configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
              }
              DeviceKey.write(school.server, nil)
              school.device = nil
              if let device { _ = try? await school.call("unlinkDevice", ["id": device]) }
              _ = try await school.call("logout")
            }
          }
        }
        Button("Zum Heft") { show = false }.keyboardShortcut(.cancelAction)
      }
      if school.busy { ProgressView().progressViewStyle(.linear) }
      if !school.notice.isEmpty {
        Text(school.notice).foregroundStyle(.orange).textSelection(.enabled)
      }
      Divider()
      if school.user.isEmpty { entrance } else { courses }
    }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).disabled(school.busy)
      .sheet(item: $sheet) { s in
        if s == .tasks {
          TasksView(m: m, school: school) {
            sheet = nil
            // A page that was opened from the list must be visible.
            if m.page.id != before { show = false }
          }.onAppear { before = m.page.id }
        } else {
          RaffleView(school: school) { sheet = nil }
        }
      }
  }
  var entrance: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label("KURSZUGANG", systemImage: "network").font(.caption.bold()).tracking(1.5)
        .foregroundStyle(Color.accentColor)
      Text("Mit Schulserver verbinden").font(.title.bold())
      TextField("https://kurse.beispiel.de", text: $school.server)
      TextField("Benutzername", text: $login)
      SecureField("Passwort", text: $password)
      Toggle("Auf diesem Gerät angemeldet bleiben", isOn: $stay)
        .help("Nur auf eigenen Geräten einschalten. Der Zugang liegt im Schlüsselbund.")
      Button("Anmelden") {
        school.run {
          defer { password = "" }
          school.server = school.server.trimmingCharacters(in: .whitespacesAndNewlines)
          if school.server.hasSuffix("/") { school.server.removeLast() }
          let result = try await school.call("login", ["login": login, "password": password])
          guard let u = result["user"] as? JSON else { throw SchoolError("Konto fehlt") }
          if u["reset"] as? Bool == true {
            _ = try await school.call("logout")
            throw SchoolError("Bitte das Startpasswort zuerst im Browser ändern.")
          }
          school.user = u
          UserDefaults.standard.set(school.server, forKey: "Kursserver")
          await school.remember(stay)
          do { try await school.sync(m, all: true) } catch {
            if school.courses.isEmpty { school.reset() }
            throw error
          }
        }
      }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
      Text(
        "Danach stehen deine Kurse in der Heftliste, und du kannst eigene Hefte abgleichen. Geladene Seiten bleiben auch ohne Verbindung auf diesem Gerät."
      ).foregroundStyle(.secondary)
    }.textFieldStyle(.roundedBorder).controlSize(.large).padding(32).frame(width: 454)
      .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
      .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.accentColor.opacity(0.2)))
      .shadow(color: Color.blue.opacity(0.14), radius: 24, y: 12).frame(
        maxWidth: .infinity, maxHeight: .infinity
      ).background(
        RadialGradient(
          colors: [Color.blue.opacity(0.2), Color.clear], center: .center, startRadius: 40,
          endRadius: 520))
  }
  var courses: some View {
    HStack(alignment: .top, spacing: 22) {
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          Text("Kurse").font(.headline)
          ForEach(school.courses.map { $0.text("id") }, id: \.self) { id in
            HStack {
              Button(school.courses.first { $0.text("id") == id }?.text("title") ?? "") {
                school.cid = id
                group = nil
                titles = nil
                school.run { try await school.refresh() }
              }.foregroundStyle(school.cid == id ? Color.accentColor : Color.primary)
              CountBadge(count: school.overview[id]?.badge ?? 0)
            }
          }
          if school.teacher {
            Divider()
            TextField("Neuer Kurs", text: $courseName).textFieldStyle(.roundedBorder)
            Button("Kurs anlegen") {
              school.run {
                let response = try await school.call("createCourse", ["title": courseName])
                courseName = ""
                school.cid = response.text("id")
                try await school.refresh(all: true)
              }
            }.disabled(courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if school.modern == true { ArchivedCourses(m: m, school: school) }
          }
          if let url = URL(string: school.server) {
            Divider()
            Link("Im Browser öffnen ↗", destination: url)
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.padding(14).frame(width: 236).background(
        Color.accentColor.opacity(0.065), in: RoundedRectangle(cornerRadius: 16))
      ScrollView {
        if school.cid.isEmpty {
          Text("Dir ist noch kein Kurs zugewiesen.").foregroundStyle(.secondary)
        } else {
          VStack(alignment: .leading, spacing: 18) {
            Button {
              school.openBook(m, school.cid)
              m.showSide = true
              show = false
            } label: {
              Label("Kursnotizbuch öffnen", systemImage: "book")
            }.buttonStyle(.borderedProminent).controlSize(.large)
            HStack {
              Button {
                sheet = .tasks
              } label: {
                HStack {
                  Label(school.teacher ? "Aufgaben" : "Meine Aufgaben", systemImage: "checklist")
                  CountBadge(count: school.overview[school.cid]?.badge ?? 0)
                }
              }
              if school.teacher {
                Button { sheet = .raffle } label: { Label("Zufallswahl", systemImage: "dice") }
              }
            }.controlSize(.large)
            if school.teacher {
              ActiveCodes(m: m, school: school)
              Divider()
              manage
              Divider()
              CourseSettings(m: m, school: school).id(school.cid)
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }
  }
  func change(_ op: String, _ args: JSON) {
    school.run {
      _ = try await school.call(op, args)
      group = nil
      titles = nil
      try await school.sync(m)
    }
  }
  @ViewBuilder var manage: some View {
    let d = school.detail
    let students = d.rows("members").filter { $0.text("role") == "student" }
    let groups = d.rows("groups")
    PupilView(m: m, school: school).id(school.cid)
    Divider()
    HStack {
      Text("Gruppen").font(.title3.bold())
      Button("Neue Gruppe") { group = ["title": "", "members": [String]()] }
    }
    Text("Lernende sehen Gruppen nicht.").foregroundStyle(.secondary)
    ForEach(groups.map { $0.text("id") }, id: \.self) { id in
      let g = groups.first { $0.text("id") == id } ?? [:]
      let list = g["members"] as? [String] ?? []
      HStack {
        VStack(alignment: .leading) {
          Text(g.text("title")).fontWeight(.medium)
          Text(students.filter { list.contains($0.text("id")) }.map { $0.text("name") }.joined(separator: ", "))
            .font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Button("Bearbeiten") { group = g }
        Button("Löschen", role: .destructive) {
          m.question = Question(title: "Gruppe „\(g.text("title"))“ löschen? Hefte und Arbeiten bleiben erhalten.", button: "Löschen") {
            change("deleteGroup", ["id": id])
          }
        }
      }
    }
    if let g = group {
      VStack(alignment: .leading, spacing: 8) {
        TextField(
          "Name der Gruppe",
          text: Binding(get: { group?.text("title") ?? "" }, set: { group?["title"] = $0 }))
          .textFieldStyle(.roundedBorder)
        ForEach(students.map { $0.text("id") }, id: \.self) { id in
          Toggle(
            students.first { $0.text("id") == id }?.text("name") ?? "",
            isOn: Binding(
              get: { (group?["members"] as? [String])?.contains(id) == true },
              set: { on in
                let rest = (group?["members"] as? [String] ?? []).filter { $0 != id }
                group?["members"] = on ? rest + [id] : rest
              }))
        }
        HStack {
          Button("Abbrechen") { group = nil }
          Button("Speichern") {
            let known = Set(students.map { $0.text("id") })
            var args: JSON = [
              "course": school.cid, "title": g.text("title"),
              "members": (g["members"] as? [String] ?? []).filter(known.contains),
            ]
            if !g.text("id").isEmpty { args["id"] = g.text("id") }
            change("saveGroup", args)
          }.buttonStyle(.borderedProminent).disabled(g.text("title").isEmpty)
        }
      }.padding(14).background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }
    Divider()
    Text("Standardabschnitte im Schülerheft").font(.title3.bold())
    Text("Ein Name je Zeile. Auch später beigetretene Personen bekommen sie.").foregroundStyle(.secondary)
    TextField(
      "Standardabschnitte",
      text: Binding(
        get: { titles ?? (d["standards"] as? [String] ?? []).joined(separator: "\n") },
        set: { titles = $0 }), axis: .vertical
    ).lineLimit(2...10).textFieldStyle(.roundedBorder).frame(maxWidth: 420)
    if let titles {
      Button("Abschnitte speichern") {
        change(
          "standards",
          [
            "course": school.cid,
            "titles": titles.components(separatedBy: "\n").map {
              $0.trimmingCharacters(in: .whitespaces)
            }.filter { !$0.isEmpty },
          ])
      }.buttonStyle(.borderedProminent)
    }
    let trash = d.rows("trash")
    if !trash.isEmpty {
      Divider()
      Text("Kurspapierkorb").font(.title3.bold())
      ForEach(trash.map { $0.text("id") }, id: \.self) { id in
        HStack {
          Text(trash.first { $0.text("id") == id }?.text("title") ?? "")
          Spacer()
          Button("Zurückholen") { change("restoreNode", ["id": id]) }
        }
      }
    }
  }
}
