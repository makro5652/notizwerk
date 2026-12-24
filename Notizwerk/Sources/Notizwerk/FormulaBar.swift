import SwiftUI

private final class EquationPreview: NSView {
  override var isFlipped: Bool { true }
  var box: MathBox? { didSet { needsDisplay = true } }
  override func draw(_ dirtyRect: NSRect) {
    guard let box, let context = NSGraphicsContext.current?.cgContext else { return }
    let z = min(
      1, (bounds.width - 12) / max(1, box.width), (bounds.height - 8) / max(1, box.height))
    guard z > 0 else { return }
    context.saveGState()
    context.translateBy(
      x: (bounds.width - z * box.width) / 2, y: (bounds.height - z * box.height) / 2)
    context.scaleBy(x: z, y: z)
    box.paint(.zero, .black)
    context.restoreGState()
  }
}
private struct FormulaPreview: NSViewRepresentable {
  let box: MathBox
  func makeNSView(context: Context) -> EquationPreview { EquationPreview() }
  func updateNSView(_ view: EquationPreview, context: Context) { view.box = box }
}

struct FormulaBar: View {
  @ObservedObject var board: Board
  let draft: EquationDraft
  @State var source: String
  @State var size: Double
  @FocusState var focus: Bool
  init(_ draft: EquationDraft, board: Board) {
    self.draft = draft
    self.board = board
    _source = State(initialValue: draft.original?.value ?? "")
    _size = State(initialValue: draft.original?.ink.width ?? max(18, board.fontSize))
  }
  static let samples = [
    ("Bruch", "{a + b} over {c + d}"), ("Wurzel", "sqrt {a^2 + b^2}"),
    ("Potenz und Index", "x_1^2 + x_2^2"),
    ("Lösungsformel", "x_{1,2} = {-b +- sqrt {b^2 - 4 a c}} over {2 a}"),
    ("Summe", "sum from {i=1} to n i^2"), ("Integral", "int from 0 to 1 x^2 dx = 1 over 3"),
    ("Matrix", "( matrix {a # b ## c # d} )"), ("Trigonometrie", "sin (%alpha) = a over c"),
    ("Chemie", "2 H_2 + O_2 rightarrow 2 H_2 O"),
    ("Reaktionsgleichung", "Ca^{2+} + 2 Cl^- rightarrow CaCl_2"),
    ("N-te Wurzel", "nroot 3 {x + 1}"),
    ("Mehrzeilig", "a^2 + b^2 = c^2 newline c = sqrt {a^2 + b^2}"),
  ]
  func submit() {
    do { try board.commitFormula(draft, source: source, size: size) } catch {
      board.error = error.localizedDescription
    }
  }
  var body: some View {
    let result = Result { try FormulaParser.parse(source, size: size) }
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Label("Formel", systemImage: "function").font(.headline)
        Menu("Vorlagen") {
          ForEach(Self.samples.indices, id: \.self) { i in
            Button(Self.samples[i].0) {
              let sample = Self.samples[i].1
              source += (source.isEmpty ? "" : " ") + sample
              focus = true
            }
          }
        }.fixedSize()
        Stepper("\(Int(size)) pt", value: $size, in: 8...100).fixedSize()
        Spacer()
        Button("Abbrechen") { board.equation = nil }.keyboardShortcut(.cancelAction)
        Button(draft.original == nil ? "Einfügen" : "Übernehmen") { submit() }
          .buttonStyle(.borderedProminent).disabled((try? result.get()) == nil)
      }
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 5) {
          TextField("z. B. {a + b} over c", text: $source).font(.system(.body, design: .monospaced))
            .textFieldStyle(.roundedBorder).focused($focus).onSubmit {
              if case .success = result { submit() }
            }
          if case .failure(let error) = result, !source.isEmpty {
            Text(error.localizedDescription).foregroundStyle(.orange).font(.caption)
          } else {
            Text("Bruch: over    Wurzel: sqrt    Hoch: ^    Tief: _    Gruppe: { }").font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        Group {
          if case .success(let box) = result {
            FormulaPreview(box: box)
          } else {
            Text("Vorschau").foregroundStyle(Color.gray)
          }
        }.frame(minWidth: 140, maxWidth: .infinity).frame(height: 78).background(
          .white, in: RoundedRectangle(cornerRadius: 7))
      }
    }.padding(.horizontal, 14).padding(.vertical, 9).background(AquaChrome()).onAppear {
      focus = true
    }
  }
}
