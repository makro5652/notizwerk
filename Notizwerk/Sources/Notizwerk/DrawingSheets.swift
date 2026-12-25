import SwiftUI

struct DrawingSheets: ViewModifier {
  @ObservedObject var m: Board
  func body(content: Content) -> some View {
    content
      .sheet(isPresented: $m.stickerPanel) { StickerPanel(m: m) }
      .sheet(item: $m.transcript) { TranscriptPanel(m: m, transcript: $0) }
  }
}
extension Desk {
  @ViewBuilder var stickerItems: some View {
    Button("Eigene Sticker …") { m.stickerPanel = true }
    Button("Auswahl als Sticker speichern …") { m.promptSticker() }
      .disabled(m.stickerSelection.isEmpty)
  }
  var cropBar: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 12) {
        Text("Zuschneiden").font(.callout.bold())
        Button("Fertig") { m.finishCrop() }.buttonStyle(.borderedProminent)
        Button("Zurücksetzen") {
          m.cropDraft?.unit = Item.whole
          m.canvas?.needsDisplay = true
        }
        Button("Abbrechen") {
          m.cropDraft = nil
          m.canvas?.needsDisplay = true
        }
        Text("Griffe ziehen, um den Ausschnitt zu wählen.").font(.caption).foregroundStyle(.secondary)
      }.fixedSize().padding(.horizontal, 14).frame(height: 46)
    }.frame(height: 46)
  }
}

struct StickerPanel: View {
  let m: Board
  @Environment(\.dismiss) var dismiss
  @State var list = [Sticker]()
  @State var search = ""
  @State var failure: String?
  @State var renaming: Sticker?
  @State var removing: Sticker?
  @State var name = ""
  var shown: [Sticker] {
    list.filter { search.isEmpty || $0.name.localizedStandardContains(search) }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Eigene Sticker").font(.title2.bold())
        Spacer()
        Button("Schließen") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      TextField("Sticker suchen", text: $search).textFieldStyle(.roundedBorder)
      if let failure {
        Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
          .textSelection(.enabled)
        Spacer()
      } else if shown.isEmpty {
        Text(
          list.isEmpty
            ? "Noch keine eigenen Sticker. Wähle etwas auf der Seite aus und dann im Menü „Sticker“ die Zeile „Auswahl als Sticker speichern“."
            : "Kein Sticker passt zur Suche."
        ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Spacer()
      } else {
        ScrollView {
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 12)], spacing: 12) {
            ForEach(shown) { cell($0) }
          }
        }
      }
    }.padding(20).frame(minWidth: 340, idealWidth: 560, minHeight: 360, idealHeight: 520)
      .onAppear(perform: load)
      .alert(
        "Sticker umbenennen",
        isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
        presenting: renaming
      ) { sticker in
        TextField("Name", text: $name)
        Button("Umbenennen") {
          let new = name.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !new.isEmpty else { return }
          change { list in
            if let i = list.firstIndex(where: { $0.id == sticker.id }) { list[i].name = new }
          }
        }
        Button("Abbrechen", role: .cancel) {}
      }
      .confirmationDialog(
        "„\(removing?.name ?? "")“ löschen?",
        isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
        titleVisibility: .visible, presenting: removing
      ) { sticker in
        Button("Löschen", role: .destructive) { change { $0.removeAll { $0.id == sticker.id } } }
        Button("Abbrechen", role: .cancel) {}
      }
  }
  func load() {
    do {
      list = try m.stickers()
      failure = nil
    } catch { failure = error.localizedDescription }
  }
  func change(_ f: (inout [Sticker]) -> Void) {
    m.changeStickers(f)
    load()
  }
  func rename(_ sticker: Sticker) {
    name = sticker.name
    renaming = sticker
  }
  func cell(_ sticker: Sticker) -> some View {
    VStack(spacing: 4) {
      Button {
        dismiss()
        m.insertSticker(sticker)
      } label: {
        StickerPreview(items: sticker.items, folder: m.assets, privacy: m.privacy)
      }.buttonStyle(.plain).accessibilityLabel("\(sticker.name) einfügen")
      HStack(spacing: 2) {
        Text(sticker.name).font(.callout).lineLimit(1)
        Spacer(minLength: 0)
        Menu {
          Button("Umbenennen …") { rename(sticker) }
          Button("Löschen …", role: .destructive) { removing = sticker }
        } label: {
          Image(systemName: "ellipsis.circle").frame(minWidth: 28, minHeight: 28)
        }.menuStyle(.button).buttonStyle(.plain).fixedSize()
          .accessibilityLabel("\(sticker.name) bearbeiten")
      }
    }
  }
}
struct StickerPreview: View {
  let items: [Item], folder: URL, privacy: Bool
  @State private var picture: NSImage?
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 8).fill(.white)
      if let picture { Image(nsImage: picture).resizable().scaledToFit().padding(4) }
    }.frame(height: 110).overlay(
      RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3))
    ).contentShape(Rectangle())
      .task {
        // Private content never shows up in class view.
        let shown = items.map { old in
          var t = old
          t.hidden = privacy && old.hidden
          t.layer = nil
          return t
        }
        let folder = folder
        picture = await Task.detached(priority: .utility) {
          Paint(folder).miniature(Sheet(grid: .plain, items: shown))
        }.value
      }
  }
}

struct TranscriptPanel: View {
  let m: Board
  let transcript: Transcript
  @State var text: String
  @Environment(\.dismiss) var dismiss
  init(m: Board, transcript: Transcript) {
    self.m = m
    self.transcript = transcript
    _text = State(initialValue: transcript.text)
  }
  func apply(_ replace: Bool) {
    dismiss()
    m.applyTranscript(transcript, text, replace: replace)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Erkannte Handschrift prüfen").font(.title2.bold())
      Text("Verbessere den Text, bevor du ihn übernimmst.").foregroundStyle(.secondary)
      TextEditor(text: $text).font(.body).frame(minHeight: 120).padding(4)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.4)))
        .accessibilityLabel("Erkannter Text")
      HStack {
        Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        Button("Daneben einfügen") { apply(false) }
        Button("Ersetzen") { apply(true) }.buttonStyle(.borderedProminent)
      }
    }.padding(20).frame(minWidth: 340, idealWidth: 480, minHeight: 280, idealHeight: 320)
  }
}
