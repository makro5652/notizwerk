import PDFKit
import SwiftUI

typealias JSON = [String: Any]
extension Dictionary where Key == String, Value == Any {
  func text(_ key: String) -> String { self[key] as? String ?? "" }
  func rows(_ key: String) -> [JSON] { self[key] as? [JSON] ?? [] }
}
struct SchoolError: LocalizedError {
  var errorDescription: String?
  init(_ message: String) { errorDescription = message }
}
struct PDFPreview: NSViewRepresentable {
  let doc: PDFDocument
  func makeNSView(context: Context) -> PDFView {
    let v = PDFView()
    v.document = doc
    v.autoScales = true
    v.displayMode = .singlePageContinuous
    return v
  }
  func updateNSView(_ view: PDFView, context: Context) {}
}
extension Board {
  func document(_ pages: [Sheet]) throws -> PDFDocument {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".pdf")
    defer { try? FileManager.default.removeItem(at: tmp) }
    try exportPDF(tmp, pages)
    guard let doc = PDFDocument(data: try Data(contentsOf: tmp)) else {
      throw SchoolError("PDF konnte nicht geöffnet werden.")
    }
    return doc
  }
  func snapshots(_ pages: [Sheet]) throws -> [JSON] {
    var result = [JSON]()
    for sheet in pages {
      let doc = try document([sheet])
      for i in 0..<doc.pageCount {
        guard let pg = doc.page(at: i), result.count < 40 else {
          throw SchoolError("Maximal 40 Blätter.")
        }
        let size = pg.bounds(for: .mediaBox).size
        let img = pg.thumbnail(
          of: CGSize(width: size.width * 2, height: size.height * 2), for: .mediaBox)
        guard let tiff = img.tiffRepresentation,
          let jpeg = NSBitmapImageRep(data: tiff)?.representation(
            using: .jpeg, properties: [.compressionFactor: 0.86])
        else { throw SchoolError("Bild konnte nicht erstellt werden.") }
        result.append([
          "title": sheet.name, "landscape": size.width > size.height, "body": "",
          "image": "data:image/jpeg;base64," + jpeg.base64EncodedString(),
        ])
      }
    }
    return result
  }
  func receive(_ data: JSON, server: String, user: String, book: String, section: String) throws {
    guard let job = data["job"] as? JSON, let rev = job["rev"] as? Int else {
      throw SchoolError("Arbeitsstand fehlt.")
    }
    let pages = data.rows("pages")
    let work = data.rows("content")
    let batch = UUID()
    guard !pages.isEmpty, pages.count == work.count else {
      throw SchoolError("Blätter unvollständig.")
    }
    var sheets = [Sheet]()
    for (i, p) in pages.enumerated() {
      let layer = work[i]
      let land = p["landscape"] as? Bool == true
      let paper: Paper = land ? .landscape : .portrait
      let w = paper.size.width
      let h = paper.size.height
      let src = layer.text("snapshot").isEmpty ? p.text("image") : layer.text("snapshot")
      var objects = [Item]()
      if !src.isEmpty {
        guard let raw = src.components(separatedBy: ",").last, let bytes = Data(base64Encoded: raw),
          let img = NSImage(data: bytes), img.size.width > 0, img.size.height > 0
        else { throw SchoolError("Bild konnte nicht gelesen werden.") }
        let ratio = min(w / img.size.width, h / img.size.height)
        let a = ratio * img.size.width
        let b = ratio * img.size.height
        let asset = UUID().uuidString + (src.hasPrefix("data:image/png") ? ".png" : ".jpg")
        try bytes.write(to: assets.appendingPathComponent(asset))
        objects.append(
          Item(
            kind: .image, box: CGRect(x: (w - a) / 2, y: (h - b) / 2, width: a, height: b),
            asset: asset, locked: true))
      }
      for stroke in layer.rows("strokes") {
        var t = Item(kind: .pen)
        t.ink.width = (stroke["width"] as? Double ?? 3) * w / 800
        t.ink.enabled = false
        t.ink.color = String(stroke.text("color").dropFirst())
        t.points = (stroke["points"] as? [[Double]] ?? []).compactMap {
          $0.count == 2 ? CGPoint(x: $0[0] * w, y: $0[1] * h) : nil
        }
        t.finish()
        objects.append(t)
      }
      for label in layer.rows("texts") {
        let x = (label["x"] as? Double ?? 0) * w
        let y = (label["y"] as? Double ?? 0) * h
        var t = Item(
          kind: .text, box: CGRect(x: x, y: y, width: max(10, w - x), height: 60),
          value: label.text("text"))
        t.ink.color = String(label.text("color").dropFirst())
        t.ink.width = (label["size"] as? Double ?? 17) * w / 800
        objects.append(t)
      }
      var s = Sheet(
        book: book, name: job.text("title") + " · " + job.text("name") + " · " + String(i + 1),
        paper: paper, grid: .plain, items: objects)
      s.section = section
      s.assignment = Assignment(
        feedback: data.text("feedback"),
        server: server, user: user, job: job.text("id"), batch: batch, index: i, count: pages.count,
        rev: rev, body: p.text("body"), answer: layer.text("answer"), landscape: land)
      sheets.append(s)
    }
    checkpoint()
    let start = lib.pages.count
    lib.pages += sheets
    go(start)
    save()
  }
}
final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
@MainActor final class School: ObservableObject {
  weak var board: Board?
  @Published var syncStatus = ""
  @Published var server = UserDefaults.standard.string(forKey: "Kursserver") ?? ""
  @Published var user = JSON()
  @Published var courses = [JSON]()
  @Published var detail = JSON()
  @Published var cid = ""
  @Published var sid = ""
  @Published var notice = ""
  @Published var busy = false
  var session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
  var teacher: Bool { user.text("role") != "student" }
  func call(_ op: String, _ args: JSON = [:]) async throws -> JSON {
    guard let u = URL(string: server), let host = u.host, !host.isEmpty, u.user == nil,
      u.password == nil, u.query == nil, u.fragment == nil, u.path.isEmpty || u.path == "/",
      u.scheme == "https" || (u.scheme == "http" && ["localhost", "127.0.0.1"].contains(host))
    else { throw SchoolError("Serveradresse als https://kurse.beispiel.de eingeben.") }
    var req = URLRequest(url: u.appendingPathComponent("api"))
    req.httpMethod = "POST"
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue("1", forHTTPHeaderField: "X-Notizwerk")
    var json = args
    json["op"] = op
    req.httpBody = try JSONSerialization.data(withJSONObject: json)
    let (bytes, response) = try await session.data(for: req)
    guard let obj = try JSONSerialization.jsonObject(with: bytes) as? JSON else {
      throw SchoolError("Serverantwort ungültig.")
    }
    if (response as? HTTPURLResponse)?.statusCode == 401 {
      user = [:]
      courses = []
      detail = [:]
      cid = ""
      sid = ""
    }
    if let e = obj["error"] as? String { throw SchoolError(e) }
    return obj
  }
  func run(_ operation: @escaping @MainActor () async throws -> Void) {
    guard !busy else { return }
    busy = true
    notice = ""
    Task {
      defer { busy = false }
      do { try await operation() } catch { notice = error.localizedDescription }
    }
  }
  func refresh() async throws {
    courses = try await call("courses").rows("courses")
    if !courses.contains(where: { $0.text("id") == cid }) { cid = courses.first?.text("id") ?? "" }
    if let board { ensureBooks(board) }
    detail = cid.isEmpty ? [:] : try await call("course", ["course": cid])
    let sections = detail.rows("sections")
    if !sections.contains(where: { $0.text("id") == sid }) {
      sid =
        (detail.rows("jobs").first ?? detail.rows("live").first ?? detail.rows("materials").first)?
        .text("section") ?? sections.first?.text("id") ?? ""
    }
  }
}
struct SchoolView: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  @Binding var show: Bool
  @State var pupil = ""
  @State var courseName = ""
  @State var noteName = ""
  @State var reading: PDFDocument?
  @State var previewTitle = ""
  @State var previewNotes = ""
  @State var login = ""
  @State var password = ""
  @State var sectionName = ""
  @State var confirmation = ""
  @State var target = ""
  var sections: [JSON] { school.detail.rows("sections") }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Label("Kursnotizbücher", systemImage: "person.3.fill").font(.title2.bold())
        Spacer()
        if !school.user.isEmpty {
          Text(school.syncStatus).font(.caption).foregroundStyle(.secondary)
          Text(school.user.text("name"))
          Button("Aktualisieren") { school.run { try await school.sync(m) } }
          Button("Abmelden") {
            school.run {
              defer {
                pupil = ""
                school.syncStatus = ""
                school.user = [:]
                school.courses = []
                school.detail = [:]
                school.cid = ""
                school.sid = ""
                school.session.invalidateAndCancel()
                school.session = URLSession(
                  configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
              }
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
      if school.user.isEmpty {
        VStack(alignment: .leading, spacing: 14) {
          Label("KURSZUGANG", systemImage: "network").font(.caption.bold()).tracking(1.5)
            .foregroundStyle(Color.accentColor)
          Text("Mit Schulserver verbinden").font(.title.bold())
          TextField("https://kurse.beispiel.de", text: $school.server)
          TextField("Benutzername", text: $login)
          SecureField("Passwort", text: $password)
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
              try await school.refresh()
            }
          }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
          Text(
            "Konten, Klassen und Rückmeldungen verwaltest du im Browser. Lokal gespeicherte Hefte bleiben auch nach dem Abmelden auf diesem Mac."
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
      } else {
        HStack(alignment: .top, spacing: 22) {
          ScrollView {
            VStack(alignment: .leading, spacing: 10) {
              Text("Kurse").font(.headline)
              ForEach(school.courses.indices, id: \.self) { i in
                let c = school.courses[i]
                Button(c.text("title")) {
                  school.run {
                    pupil = ""
                    school.cid = c.text("id")
                    school.detail = [:]
                    try await school.refresh()
                  }
                }.foregroundStyle(school.cid == c.text("id") ? Color.accentColor : Color.primary)
              }
              Divider()
              navigation
              Divider()
              Text("Abschnitte").font(.headline)
              ForEach(sections.indices, id: \.self) { i in
                let s = sections[i]
                Button(s.text("title")) {
                  pupil = ""
                  school.sid = s.text("id")
                }.foregroundStyle(
                  school.sid == s.text("id") ? Color.accentColor : Color.primary)
              }
              if school.teacher && !school.cid.isEmpty {
                TextField("Neuer Abschnitt", text: $sectionName)
                Button("Abschnitt anlegen") {
                  school.run {
                    let res = try await school.call(
                      "section", ["course": school.cid, "title": sectionName])
                    pupil = ""
                    sectionName = ""
                    school.sid = res.text("id")
                    try await school.refresh()
                  }
                }
              }
              if let url = URL(string: school.server) {
                Link("Im Browser verwalten ↗", destination: url)
              }
            }.frame(maxWidth: .infinity, alignment: .leading)
          }.padding(14).frame(width: 236).background(
            Color.accentColor.opacity(0.065), in: RoundedRectangle(cornerRadius: 16))
          Divider()
          ScrollView {
            VStack(alignment: .leading, spacing: 14) {
              if selectedPerson == nil, let a = m.page.assignment,
                school.detail.rows("jobs").contains(where: { $0.text("id") == a.job }),
                a.user == school.user.text("id"),
                a.server == school.server
              {
                local(a)
                Divider()
              }
              if school.sid.isEmpty {
                Text(
                  "Keine Abschnitte vorhanden. Im Browser Kurse und Klassen einrichten oder die nächste Verteilung abwarten."
                )
              } else {
                if let person = selectedPerson {
                  Text("Heft von " + person.text("name")).font(.title2.bold())
                  Text("Alle Abschnitte · auch noch nicht abgegebene Entwürfe").foregroundStyle(
                    .secondary)
                } else {
                  shared
                  Divider()
                  if school.teacher {
                    materials
                    Divider()
                  }
                }
                Text(school.teacher ? "Arbeitsstände" : "Mein Heft").font(.title3.bold())
                let jobs = school.detail.rows("jobs").filter {
                  selectedPerson == nil
                    ? $0.text("section") == school.sid : $0.text("student") == pupil
                }
                if jobs.isEmpty {
                  Text("Noch keine Seiten in diesem Bereich.").foregroundStyle(.secondary)
                }
                ForEach(jobs.indices, id: \.self) { i in
                  let j = jobs[i]
                  HStack {
                    VStack(alignment: .leading) {
                      Text(j.text("title") + " · " + j.text("name"))
                      Text(
                        sections.first { $0.text("id") == j.text("section") }?.text("title") ?? ""
                      ).font(.caption)
                    }
                    Spacer()
                    Text(
                      [
                        "submitted": "Abgegeben", "returned": "Überarbeiten",
                        "reviewed": "Korrigiert",
                      ][j.text("state")] ?? "In Arbeit"
                    ).foregroundStyle(.secondary)
                    Button("Ansehen") { inspect("job", j.text("id")) }
                    Button("Lokale Kopie laden") {
                      school.run { try await loadJob(j.text("id")) }
                    }
                  }
                }
                Text(
                  "Jeder Download legt eine neue Kopie an. Lokale Änderungen bleiben erhalten. Für Rückmeldungen und aktuelle Stände im Browser öffnen."
                ).foregroundStyle(.secondary)
              }
            }.frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      }
    }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).disabled(school.busy)
      .overlay {
        if let reading {
          VStack {
            HStack {
              Text(previewTitle).font(.headline)
              Spacer()
              Button("Zurück zum Kurs") { self.reading = nil }
            }
            HStack {
              PDFPreview(doc: reading)
              if !previewNotes.isEmpty {
                ScrollView {
                  Text(previewNotes).textSelection(.enabled).frame(
                    maxWidth: .infinity, alignment: .leading)
                }.frame(width: 260)
              }
            }
          }.padding().background(Color(nsColor: .windowBackgroundColor))
        }
      }
      .confirmationDialog(
        confirmation,
        isPresented: Binding(get: { !confirmation.isEmpty }, set: { if !$0 { confirmation = "" } }),
        titleVisibility: .visible
      ) {
        Button("Bestätigen") {
          let action = target
          if action == "live" {
            school.run {
              try await school.sharePage(m, page: m.page)
              try await school.refresh()
            }
          } else if action == "submit" {
            send(true)
          } else {
            school.run {
              var args: JSON = ["section": school.sid]
              if !action.isEmpty { args["material"] = action }
              let result = try await school.call("distribute", args)
              try await school.refresh()
              school.notice = String(result["count"] as? Int ?? 0) + " neue Arbeitskopien"
            }
          }
        }
        Button("Abbrechen", role: .cancel) {}
      }
  }
  func local(_ a: Assignment) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Lokale Kopie · " + m.page.name).font(.headline)
      Text(a.body).textSelection(.enabled)
      if let feedback = a.feedback, !feedback.isEmpty {
        Text("Rückmeldung · " + feedback).foregroundStyle(Color.accentColor).textSelection(.enabled)
      }
      if school.teacher {
        Text(a.answer).textSelection(.enabled)
      } else {
        TextField(
          "Antwort zu diesem Blatt",
          text: Binding(
            get: { m.page.assignment?.answer ?? "" },
            set: { v in
              m.lib.pages[m.current].assignment?.answer = v
              m.changed()
            }), axis: .vertical
        ).lineLimit(2...8)
        Text(
          "Alle Blätter dieser Kopie werden als sichtbare A4-Druckbilder gesendet. Private Inhalte fehlen. Die ursprünglichen Objekte bleiben lokal."
        ).foregroundStyle(.secondary)
        HStack {
          Toggle(
            "Automatisch synchronisieren",
            isOn: Binding(
              get: { m.lib.autoDrafts?[a.batch.uuidString] != nil },
              set: { enabled in
                var drafts = m.lib.autoDrafts ?? [:]
                drafts[a.batch.uuidString] = enabled ? "" : nil
                m.lib.autoDrafts = drafts
                m.changed()
              }))
          Button("Entwurf synchronisieren") { send(false) }
          Button("Abgeben …") {
            target = "submit"
            confirmation = "Alle Blätter abgeben und für die Korrektur sperren?"
          }
        }
      }
    }
  }
  func send(_ submit: Bool) {
    school.run {
      guard let a = m.page.assignment, a.server == school.server, a.user == school.user.text("id"),
        !school.teacher
      else { return }
      try await school.sendDraft(m, a, submit: submit)
      school.notice = submit ? "Abgegeben" : "Entwurf gesichert"
      try await school.refresh()
    }
  }
  var materials: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Materialien").font(.title3.bold())
      Text(
        "Material bleibt zunächst privat. Teile es zum Lesen oder verteile bearbeitbare Kopien an die Klasse."
      ).foregroundStyle(.secondary)
      HStack {
        Button("Seite bereitstellen") { publish([m.page], m.page.name) }
        if let section = m.page.section {
          let pages = m.lib.pages.filter { $0.book == m.page.book && $0.section == section }
          Button("Abschnitt „" + section + "“ als Paket (" + String(pages.count) + ")") {
            publish(pages, section)
          }
        }
      }
      let list = school.detail.rows("materials").filter { $0.text("section") == school.sid }
      ForEach(list.indices, id: \.self) { i in
        HStack {
          Text(list[i].text("title"))
          Spacer()
          Button("Ansehen") { inspect("material", list[i].text("id")) }
          let shared = list[i]["shared"] as? Int == 1
          Button(shared ? "Freigabe beenden" : "Zum Lesen teilen") {
            school.run {
              _ = try await school.call(
                "share", ["section": school.sid, "material": list[i].text("id"), "shared": !shared])
              try await school.refresh()
            }
          }
          Button("Verteilen …") {
            target = list[i].text("id")
            confirmation = "Dieses Material an die ganze Klasse verteilen?"
          }
        }
      }
      if !list.isEmpty {
        Button("Gesamten Abschnitt verteilen …") {
          target = ""
          confirmation = "Alle Materialien an die ganze Klasse verteilen?"
        }
      }
    }
  }
  func publish(_ pages: [Sheet], _ name: String) {
    school.run {
      let snapshots = try m.snapshots(pages)
      _ = try await school.call(
        "publish", ["title": name, "pages": snapshots, "section": school.sid])
      try await school.refresh()
      school.notice = "Material ist bereit."
    }
  }
}
