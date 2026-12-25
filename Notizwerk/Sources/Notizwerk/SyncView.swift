import SwiftUI

// One switch per notebook. Nothing leaves the device before its switch is on.
struct SyncPanel: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  @ObservedObject var sync: BookSyncer
  @Binding var show: Bool
  let connect: () -> Void
  @State private var ending: Node?
  @State private var busy: UUID?
  @State private var problem = ""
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
          Text(sync.status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        if let p = sync.progress { ProgressView(value: p) }
      } else {
        HStack {
          Text("Zum Abgleichen bitte mit deinem Server verbinden.")
          Spacer()
          Button("Verbinden …") {
            show = false
            connect()
          }.buttonStyle(.borderedProminent)
        }.padding(12).background(teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
      }
      if !problem.isEmpty { Text(problem).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 4) {
          Text("Auf diesem Gerät").font(.headline)
          ForEach(books) { row($0) }
          if !elsewhere.isEmpty {
            Text("Nur auf dem Server").font(.headline).padding(.top, 10)
            ForEach(elsewhere.map { $0.text("id") }, id: \.self) { id in
              if let b = elsewhere.first(where: { $0.text("id") == id }), let uuid = UUID(uuidString: id) {
                HStack {
                  VStack(alignment: .leading) {
                    Text(b.text("title"))
                    Text("\(b["pages"] as? Int ?? 0) Seiten").font(.caption).foregroundStyle(.secondary)
                  }
                  Spacer()
                  if busy == uuid { ProgressView().controlSize(.small) }
                  Button("Auf dieses Gerät holen") { act(uuid) { try await sync.turnOn(uuid, b.text("title")) } }
                    .disabled(busy != nil || sync.running)
                }.padding(.vertical, 5)
              }
            }
          }
        }
      }
      if sync.online && sync.quota > 0 {
        Text(
          "Speicher auf dem Server: \(size(sync.used)) von \(size(sync.quota)). Wer den Server betreibt, kann die Inhalte technisch lesen."
        ).font(.caption).foregroundStyle(.secondary)
      }
    }.padding(20).frame(minWidth: 480, idealWidth: 600, minHeight: 440, idealHeight: 580)
      .task(id: sync.online) { if sync.online { await attempt { try await sync.refresh() } } }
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
          Text(foreign ? "Gehört zu einem anderen Konto" : "\(m.outline.treePages(n.id).count) Seiten")
            .font(.caption).foregroundStyle(.secondary)
        }
      }.toggleStyle(.switch).disabled(!sync.online || foreign || busy != nil || sync.running)
      if busy == n.id { ProgressView().controlSize(.small) }
    }.padding(.vertical, 5)
  }
  private func size(_ bytes: Double) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
  private func act(_ id: UUID?, _ step: @escaping @MainActor () async throws -> Void) {
    busy = id
    Task {
      await attempt(step)
      busy = nil
    }
  }
  private func attempt(_ step: @MainActor () async throws -> Void) async {
    problem = ""
    do { try await step() } catch { problem = error.localizedDescription }
  }
}
