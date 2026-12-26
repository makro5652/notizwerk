import SwiftUI

// One switch per notebook. Nothing leaves the device before its switch is on.
struct SyncPanel: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  @ObservedObject var sync: BookSyncer
  @Binding var show: Bool
  let connect: () -> Void
  @State private var ending: Node?
  @State private var busy = Set<UUID>()
  @State private var problem = ""
  @State private var web: UUID?
  @State private var password = ""
  // Nested notebooks go along with the outer one, course notebooks have their own way.
  private var books: [Node] {
    let o = m.outline
    return (m.lib.nodes ?? []).filter { $0.kind == .book && $0.course == nil && o.shelf($0.id)?.id == $0.id }
  }
  private var elsewhere: [JSON] {
    let here = Set((m.lib.nodes ?? []).map(\.id.uuidString))
    return sync.remote.filter { !here.contains($0.text("id").uppercased()) }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("Abgleich", systemImage: "arrow.triangle.2.circlepath").font(.title2.bold())
        Spacer()
        if sync.online {
          Button("Jetzt abgleichen") { act(nil) { await sync.run() } }.disabled(sync.running)
        }
        Button("Fertig") { show = false }.keyboardShortcut(.cancelAction)
      }
      Text(
        "Eingeschaltete Hefte sind auf allen deinen Geräten gleich. Jedes Heft wird einzeln eingeschaltet, alle anderen bleiben nur auf diesem Gerät."
      ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      if sync.online {
        HStack(spacing: 10) {
          Text("Angemeldet als " + school.user.text("name")).font(.callout.weight(.medium))
          Text(sync.status).font(.caption).foregroundStyle(.secondary).lineLimit(3)
        }
        if school.license.number("books") != nil { Text("Hefte in deinem Tarif: " + school.booksText).font(.callout) }
        if let p = sync.progress {
          ProgressView(value: p)
          Text("Du kannst das Fenster schließen und weiterarbeiten, der Abgleich läuft im Hintergrund weiter.")
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      } else {
        HStack {
          Text("Zum Abgleichen bitte mit deinem Konto anmelden.")
          Spacer()
          Button("Anmelden …") {
            show = false
            connect()
          }.buttonStyle(.borderedProminent)
        }.padding(12).background(teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
      }
      if !problem.isEmpty { Text(problem).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 4) {
          Text("Auf diesem Gerät").font(.headline)
          ForEach(books) { n in
            row(n)
            if web == n.id && sync.isOn(n.id) { browser(n) }
          }
          if !elsewhere.isEmpty {
            Text("Nur auf dem Server").font(.headline).padding(.top, 10)
            ForEach(elsewhere.map { $0.text("id") }, id: \.self) { id in
              if let b = elsewhere.first(where: { $0.text("id") == id }), let uuid = UUID(uuidString: id) {
                HStack {
                  VStack(alignment: .leading) {
                    Text(b.text("title"))
                    Text(pages(b["pages"] as? Int ?? 0)).font(.caption).foregroundStyle(.secondary)
                  }
                  Spacer()
                  if busy.contains(uuid) { ProgressView().controlSize(.small) }
                  Button("Auf dieses Gerät holen") { act(uuid) { try await sync.turnOn(uuid, b.text("title")) } }
                    .disabled(busy.contains(uuid) || !school.allows("sync"))
                }.padding(.vertical, 5)
              }
            }
          }
        }
      }
      if sync.online && sync.quota > 0 {
        Text(
          "Speicher auf dem Server: \(School.size(sync.used)) von \(School.size(sync.quota)). Wer den Server betreibt, kann die Inhalte technisch lesen."
        ).font(.caption).foregroundStyle(.secondary)
      }
    }.padding(20).frame(minWidth: 480, idealWidth: 600, minHeight: 440, idealHeight: 580)
      .task(id: sync.online) { if sync.online { await attempt { try await sync.refresh(); try await sync.loadWeb() } } }
      .confirmationDialog(
        "„\(ending?.title ?? "")“ nicht mehr abgleichen?",
        isPresented: Binding(get: { ending != nil }, set: { if !$0 { ending = nil } }), titleVisibility: .visible,
        presenting: ending
      ) { n in
        Button("Nur auf diesem Gerät beenden") { act(n.id) { try await sync.turnOff(n.id, everywhere: false) } }
        Button("Überall beenden und vom Server löschen", role: .destructive) {
          act(n.id) { try await sync.turnOff(n.id, everywhere: true) }
        }
        Button("Abbrechen", role: .cancel) {}
      } message: { _ in
        Text("Das Heft selbst bleibt auf deinen Geräten.")
      }
  }
  private func row(_ n: Node) -> some View {
    let foreign = sync.foreign(n.id)
    // Notebooks that are on the server already do not count again.
    let full = school.booksFull && !sync.remote.contains { $0.text("id").uppercased() == sync.key(n.id) }
    let locked = sync.online && !sync.isOn(n.id) && (full || !school.allows("sync"))
    return HStack {
      Toggle(
        isOn: Binding(
          get: { sync.isOn(n.id) },
          set: { on in
            if on { act(n.id) { try await sync.turnOn(n.id, n.title) } } else { ending = n }
          })
      ) {
        VStack(alignment: .leading) {
          Text(n.title)
          Text(
            foreign
              ? "Gehört zu einem anderen Konto"
              : !locked
                ? pages(m.outline.treePages(n.id).count)
                : school.allows("sync") ? "Alle Hefte deines Tarifs sind belegt" : School.missing
          )
            .font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.toggleStyle(.switch).disabled(
        !sync.online || foreign || locked || busy.contains(n.id) || sync.isOn(n.id) && sync.running)
      if busy.contains(n.id) { ProgressView().controlSize(.small) }
      if sync.isOn(n.id), let s = sync.light(n.id) { SyncDot(light: s.light).help(s.text) }
      if sync.isOn(n.id) && sync.online && !foreign {
        Button {
          web = web == n.id ? nil : n.id
          password = ""
        } label: {
          Label(
            sync.address(n.id) != nil ? "Freigegeben" : sync.isShown(n.id) ? "Im Browser" : "Browser …",
            systemImage: "globe")
        }.accessibilityHint("Ansicht im Browser und Passwort einstellen")
      }
    }.padding(.vertical, 5)
  }
  private func browser(_ n: Node) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Toggle(
        "Im Browser anzeigen",
        isOn: Binding(
          get: { sync.isShown(n.id) },
          set: { on in act(n.id) { try await sync.show(n.id, on) } })
      ).disabled(busy.contains(n.id))
      Text(
        "Nach der Anmeldung steht das Heft auf \(school.server) unter „Meine Notizbücher“. Als privat markierte Objekte und ausgeblendete Ebenen fehlen dort. Änderungen erscheinen etwa eine halbe Minute nach dem Schreiben."
      ).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      if sync.isShown(n.id) && school.mayShare {
        Divider()
        if let address = sync.address(n.id) {
          HStack(alignment: .top, spacing: 14) {
            if let code = BookSyncer.code(address) {
              Image(decorative: code, scale: 1).interpolation(.none).resizable().frame(width: 110, height: 110)
                .accessibilityLabel("QR-Code der Adresse")
            }
            VStack(alignment: .leading, spacing: 8) {
              Text(address).font(.caption.monospaced()).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
              Button("Adresse kopieren") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(address, forType: .string)
              }
              Button("Freigabe beenden", role: .destructive) { act(n.id) { try await sync.share(n.id, nil) } }
            }
          }
        }
        if !school.allows("share") { NotIncluded() }
        HStack {
          SecureField("Passwort für dieses Heft (ab 8 Zeichen)", text: $password).textFieldStyle(.roundedBorder)
          Button(sync.address(n.id) == nil ? "Freigeben" : "Passwort ändern") {
            act(n.id) {
              try await sync.share(n.id, password)
              password = ""
            }
          }.disabled(password.count < 8 || busy.contains(n.id))
        }.disabled(!school.allows("share"))
        Text(
          "Wer Adresse und Passwort hat, kann das ganze Heft ohne Konto lesen. Namen und Leistungen von Lernenden gehören nicht hinein."
        ).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
    }.padding(12).background(teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
  }
  private func pages(_ n: Int) -> String { n == 1 ? "1 Seite" : "\(n) Seiten" }
  private func act(_ id: UUID?, _ step: @escaping @MainActor () async throws -> Void) {
    if let id { busy.insert(id) }
    Task {
      await attempt(step)
      if let id { busy.remove(id) }
    }
  }
  private func attempt(_ step: @MainActor () async throws -> Void) async {
    problem = ""
    do { try await step() } catch { problem = error.localizedDescription }
  }
}
