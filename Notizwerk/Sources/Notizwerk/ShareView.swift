import SwiftUI

// One button "Teilen" for everything that leaves the own screen: copies for pupils or a code.
struct ShareRequest: Identifiable {
  let id = UUID()
  var source: UUID?
  var code = false
}
enum CourseSheet: String, Identifiable {
  case tasks, raffle
  var id: String { rawValue }
}

struct CountBadge: View {
  let count: Int
  var body: some View {
    if count > 0 {
      Text("\(count)").font(.caption2.bold()).monospacedDigit().foregroundStyle(.white)
        .padding(.horizontal, 6).padding(.vertical, 1).background(Color.red, in: Capsule()).fixedSize()
    }
  }
}

extension Desk {
  // Signed out, the course notebook on the device still tells who teaches.
  var teacherHere: Bool { school.user.isEmpty ? m.page.course?.tag.staff == true : school.teacher }
  var tasksHere: Bool { !school.user.isEmpty && (!school.teacher || m.page.course?.tag.staff == true) }
  var openTasks: Int {
    school.teacher
      ? school.overview[m.page.course?.tag.course ?? ""]?.badge ?? 0
      : school.overview.values.reduce(0) { $0 + $1.badge }
  }
  func share(_ source: UUID? = nil, code: Bool = false) {
    m.finishInline()
    sharing = ShareRequest(source: source, code: code)
  }
  @ViewBuilder var courseButtons: some View {
    if !m.privacy {
      if tasksHere {
        Button {
          m.finishInline()
          courseSheet = .tasks
        } label: {
          HStack(spacing: 5) {
            Image(systemName: "checklist")
            if !school.teacher || !slim && design != "Kompakt" { Text("Aufgaben").fixedSize() }
            CountBadge(count: openTasks)
          }.frame(minWidth: 30, minHeight: 30).contentShape(Rectangle())
        }.buttonStyle(.bordered).help(school.teacher ? "Aufgaben und Abgaben" : "Meine Aufgaben")
          .accessibilityLabel("Aufgaben, \(openTasks) offen")
      }
      if teacherHere {
        Button {
          share()
        } label: {
          // Drawn here: system buttons turn grey in inactive windows and get lost.
          HStack(spacing: 5) {
            Image(systemName: "paperplane.fill")
            Text("Teilen").bold()
          }.fixedSize().padding(.horizontal, 12).frame(minHeight: 32)
            .foregroundStyle(.white).background(Color(nsColor: NSColor(hex: "0069BC")), in: Capsule())
            .contentShape(Capsule())
        }.buttonStyle(.plain).help("An Lernende verteilen oder mit Code zeigen")
      }
    }
  }
  @ViewBuilder func courseSheetView(_ sheet: CourseSheet) -> some View {
    switch sheet {
    case .tasks: TasksView(m: m, school: school) { courseSheet = nil }
    case .raffle: RaffleView(school: school) { courseSheet = nil }
    }
  }
}

struct ShareView: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  let request: ShareRequest
  let done: () -> Void
  let signIn: () -> Void
  @State var choices = [ShareChoice]()
  @State var source: UUID?
  @State var picking = false
  @State var search = ""
  @State var code = false
  @State var tree = [ShareChoice]()

  var isPrivate: Bool {
    source.map { id in m.courseTag(id) == nil && m.lib.pages.first { $0.id == id }?.course == nil } ?? false
  }
  var body: some View {
    Group {
      if school.user.isEmpty {
        explain(
          "Zum Teilen bitte zuerst als Lehrkraft am Kursserver anmelden. Danach lassen sich Seiten, Abschnitte und Ordner an Lernende verteilen oder mit einem Code zeigen.",
          "Zur Anmeldung")
      } else if !school.teacher {
        explain("Teilen können nur Lehrkräfte.", nil)
      } else if school.courses.isEmpty && !school.allows("courses") {
        explain("Teilen geht über einen Kurs. Kursnotizbücher sind nicht in deinem Tarif enthalten.", nil)
      } else if school.courses.isEmpty {
        explain("Es gibt noch keinen Kurs. Lege zuerst einen an.", "Kurs anlegen")
      } else {
        dialog
      }
    }.onAppear(perform: start)
  }
  func explain(_ text: String, _ button: String?) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Label("Teilen", systemImage: "paperplane.fill").font(.title2.bold())
      Text(text).fixedSize(horizontal: false, vertical: true)
      HStack {
        Spacer()
        Button("Abbrechen", role: .cancel) { done() }.keyboardShortcut(.cancelAction)
        if let button { Button(button) { signIn() }.buttonStyle(.borderedProminent) }
      }
    }.padding(24).frame(width: 460)
  }
  func start() {
    guard source == nil else { return }
    code = request.code
    let found = m.shareChoices(request.source, account: school.account)
    choices = found.list
    source = found.selected
    picking = source == nil
    if picking { tree = m.shareTree(account: school.account) }
    follow()
  }
  // Content of a course belongs to that course.
  func follow() {
    guard let source else { return }
    let course = m.courseTag(source)?.course ?? m.lib.pages.first { $0.id == source }?.course?.tag.course
    if let course, course != school.cid, school.active(course) {
      school.cid = course
      school.act { try await school.refresh() }
    }
  }
  var dialog: some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Label("Teilen", systemImage: "paperplane.fill").font(.title2.bold())
          Spacer()
          if picking { Button("Abbrechen", role: .cancel) { done() }.keyboardShortcut(.cancelAction) }
        }
        Picker(
          "Was", selection: Binding(
            get: { picking ? nil : source },
            set: {
              picking = $0 == nil
              if let id = $0 { source = id; follow() } else { tree = m.shareTree(account: school.account) }
            })
        ) {
          ForEach(choices) { Text($0.label).lineLimit(1).tag(Optional($0.id)) }
          Text("Anderes aus dem Baum …").tag(UUID?.none)
        }
        if source != nil, !picking {
          if isPrivate && school.courses.count > 1 {
            Picker("Kurs", selection: $school.cid) {
              ForEach(school.courses.map { $0.text("id") }, id: \.self) { id in
                Text(school.courses.first { $0.text("id") == id }?.text("title") ?? "").tag(id)
              }
            }
          }
          Picker("Weg", selection: $code) {
            Text("An Lernende verteilen").tag(false)
            Text("Mit Code zeigen").tag(true)
          }.pickerStyle(.segmented).labelsHidden()
          if isPrivate {
            Text("Dafür wird eine Vorlage in „Vorbereitung“ abgelegt, die alle Lehrkräfte des Kurses sehen. Spätere Änderungen im privaten Heft kommen dort nicht an.")
              .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          }
          if school.busy { progress }
        }
      }.padding([.horizontal, .top], 24).disabled(school.busy)
      Divider()
      if picking {
        chooser
      } else if let source {
        ScrollView {
          if code {
            CodeView(m: m, school: school, source: source, done: done, embedded: true)
          } else {
            DistributeView(m: m, school: school, source: source, done: done, embedded: true)
          }
        }.id(source.uuidString + school.cid + (code ? "c" : "v"))
      }
    }
    #if os(macOS)
      .frame(width: 540, height: 660)
    #else
      .frame(maxWidth: 560, minHeight: 560)
    #endif
  }
  var progress: some View {
    let o = m.outline
    let left = m.lib.pages.filter { $0.course == nil && m.courseTag($0.node, o)?.writable == true }.count
    return HStack {
      ProgressView().controlSize(.small)
      Text(left > 0 ? "Noch \(left) \(left == 1 ? "Seite" : "Seiten") zu übertragen …" : "Einen Moment …").font(.callout)
    }
  }
  var chooser: some View {
    let hits = tree.filter { search.isEmpty || ($0.label + " " + $0.place).localizedStandardContains(search) }
    return VStack(alignment: .leading, spacing: 8) {
      TextField("Seite, Abschnitt, Ordner oder Heft suchen", text: $search).textFieldStyle(.roundedBorder)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(hits) { c in
            Button {
              if !choices.contains(where: { $0.id == c.id }) { choices.append(c) }
              source = c.id
              picking = false
              follow()
            } label: {
              VStack(alignment: .leading, spacing: 2) {
                Text(c.label).lineLimit(1)
                if !c.place.isEmpty { Text(c.place).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
              }.frame(maxWidth: .infinity, minHeight: 40, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
          if hits.isEmpty { Text("Nichts gefunden.").foregroundStyle(.secondary) }
        }
      }
    }.padding([.horizontal, .bottom], 24)
  }
}
