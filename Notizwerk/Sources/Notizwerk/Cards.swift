import SwiftUI

struct StudyPanel: View {
  @ObservedObject var m: Board
  @State private var question = ""
  @State private var answer = ""
  @State private var reveal = false
  @State private var index = 0
  @Environment(\.dismiss) var dismiss
  var cards: [Card] { (m.lib.cards ?? []).filter { $0.book == m.page.book } }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("Lernkarten · " + m.page.book).font(.title2.bold())
        Spacer()
        Button("Schließen") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if cards.indices.contains(index) {
        let card = cards[index]
        Text("\(index+1) / \(cards.count)    ·    \(cards.filter{$0.known}.count) gewusst")
          .foregroundStyle(.secondary)
        ScrollView {
          Text(reveal ? card.back : card.front).font(.title2).textSelection(.enabled).frame(
            maxWidth: .infinity, minHeight: 130
          ).padding(10)
        }.frame(height: 170).background(teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
        HStack {
          Button(reveal ? "Frage" : "Antwort") { reveal.toggle() }
          Button(card.known ? "Wiederholen" : "Gewusst") {
            if let i = m.lib.cards?.firstIndex(where: { $0.id == card.id }) {
              m.checkpoint()
              m.lib.cards?[i].known.toggle()
              m.changed()
            }
          }
          Spacer()
          Button("Weiter") {
            reveal = false
            index = (index + 1) % cards.count
          }
        }
      } else {
        Text("Lege die erste Karte für dieses Heft an.")
      }
      Divider()
      TextField("Frage", text: $question).textFieldStyle(.roundedBorder)
      TextField("Antwort", text: $answer).textFieldStyle(.roundedBorder)
      Button("Karte hinzufügen") {
        m.checkpoint()
        m.lib.cards = (m.lib.cards ?? []) + [Card(book: m.page.book, front: question, back: answer)]
        m.changed()
        index = cards.count - 1
        reveal = false
        question = ""
        answer = ""
      }.disabled(question.isEmpty || answer.isEmpty)
    }.frame(width: 480).padding(25)
  }
}
extension Desk {
  func bookColor(_ book: String) -> Binding<Color> {
    Binding(
      get: { Color(nsColor: NSColor(hex: m.lib.colors?[book] ?? "007D74")) },
      set: { c in
        var colors = m.lib.colors ?? [:]
        colors[book] = NSColor(c).hex
        m.lib.colors = colors
        m.changed()
      })
  }
}
