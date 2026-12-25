import SwiftUI

// Pupils see what is due. Teachers see how far each task is and correct in one go.
extension Work {
  var status: (text: String, symbol: String, color: Color) {
    let time = due.map { ShortDate.text($0) } ?? ""
    switch state {
    case "submitted": return ("Abgegeben" + (late ? " · verspätet" : ""), "checkmark.circle.fill", .green)
    case "reviewed": return ("Korrigiert" + (late ? " · verspätet abgegeben" : ""), "checkmark.seal.fill", teal)
    case "returned":
      return (
        "Zurück zur Überarbeitung" + (due == nil ? "" : overdue() ? " · überfällig seit \(time)" : " · fällig \(time)"),
        "arrow.uturn.backward.circle.fill", .orange)
    default:
      if overdue() { return ("Überfällig · war fällig \(time)", "exclamationmark.circle.fill", .red) }
      return (due == nil ? "Ohne Frist" : "Fällig \(time)", "circle", .primary)
    }
  }
  var label: some View {
    Label(status.text, systemImage: status.symbol).foregroundStyle(status.color)
      .fixedSize(horizontal: false, vertical: true)
  }
}

struct TasksView: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  let done: () -> Void
  @State var expanded = Set<String>()
  @State var dating: String?
  @State var date = ShortDate.suggestion()
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label(school.teacher ? "Aufgaben" : "Meine Aufgaben", systemImage: "checklist").font(.title2.bold())
        Spacer()
        Button("Fertig") { done() }.keyboardShortcut(.cancelAction)
      }
      if school.teacher && school.courses.count > 1 {
        Picker("Kurs", selection: $school.cid) {
          ForEach(school.courses.map { $0.text("id") }, id: \.self) { id in
            Text(school.courses.first { $0.text("id") == id }?.text("title") ?? "").tag(id)
          }
        }
      }
      if school.modern == false {
        Text("Fristen gibt es erst mit einem neueren Kursserver.").font(.callout).foregroundStyle(.secondary)
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 10) {
          if school.teacher { teacherList } else { pupilList }
        }
      }
    }.padding(20)
    #if os(macOS)
      .frame(width: 600, height: 560)
    #endif
  }
  func open(_ id: UUID) {
    let there = m.open(id)
    school.opened(id)  // Also when it is the page that was open already.
    done()
    if there { return }
    school.act {
      try await school.sync(m, all: true)
      if !m.open(id) { m.error = "Diese Seite gibt es nicht mehr." }
    }
  }
  @ViewBuilder var pupilList: some View {
    let courses = school.courses.filter { school.overview[$0.text("id")]?.mine.isEmpty == false }
    if courses.isEmpty {
      Text("Zurzeit gibt es keine Aufgaben.").foregroundStyle(.secondary)
    }
    ForEach(courses.map { $0.text("id") }, id: \.self) { course in
      if school.courses.count > 1 {
        Text(school.courses.first { $0.text("id") == course }?.text("title") ?? "").font(.headline)
      }
      ForEach(school.overview[course]?.mine ?? []) { w in
        Button {
          open(w.id)
        } label: {
          HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
              HStack {
                Text(w.title).font(.title3.weight(.semibold)).lineLimit(2)
                if school.news.contains(w.id) { NewDot() }
              }
              w.label.font(.callout.weight(.medium))
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").foregroundStyle(.secondary)
          }.padding(12).frame(maxWidth: .infinity, minHeight: 60)
            .background(w.done ? Color.primary.opacity(0.04) : w.status.color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }
  }
  @ViewBuilder var teacherList: some View {
    let tasks = school.overview[school.cid]?.tasks ?? []
    if tasks.isEmpty {
      Text("In diesem Kurs ist noch nichts verteilt. Über „Teilen“ entsteht die erste Aufgabe.")
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
    ForEach(tasks) { task in
      VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 3) {
            Text(task.title).font(.headline).lineLimit(2)
            Text(task.due.map { "Fällig " + ShortDate.text($0) } ?? "Ohne Frist").font(.callout)
            Text(task.summary()).font(.callout)
              .foregroundStyle(task.overdue() > 0 ? Color.red : Color.secondary)
          }
          Spacer(minLength: 4)
          let first = task.works.first { $0.state == "submitted" } ?? task.works.first(where: \.given)
          if let first {
            if task.waiting > 0 {
              Button("Korrigieren (\(task.waiting))") { open(first.id) }.buttonStyle(.borderedProminent)
            } else {
              Button("Ansehen") { open(first.id) }.buttonStyle(.bordered)
            }
          }
        }
        HStack {
          Button {
            if expanded.remove(task.id) == nil { expanded.insert(task.id) }
          } label: {
            Label("Namen", systemImage: expanded.contains(task.id) ? "chevron.down" : "chevron.right")
              .frame(minHeight: 30).contentShape(Rectangle())
          }.buttonStyle(.plain).foregroundStyle(teal)
          Spacer()
          if school.modern == true {
            Button("Frist …") {
              date = task.due.map { max(Date(timeIntervalSince1970: $0), .now) } ?? ShortDate.suggestion()
              dating = task.id
            }.popover(isPresented: Binding(get: { dating == task.id }, set: { if !$0 { dating = nil } })) {
              VStack(alignment: .leading, spacing: 12) {
                DatePicker("Frist", selection: $date, in: Date.now...)
                HStack {
                  if task.due != nil { Button("Frist entfernen", role: .destructive) { setDue(task, nil) } }
                  Spacer()
                  Button("Speichern") { setDue(task, date) }.buttonStyle(.borderedProminent)
                }
              }.padding().frame(width: 320)
            }
          }
        }
        if expanded.contains(task.id) {
          ForEach(task.works) { w in
            Button {
              open(w.id)
            } label: {
              HStack {
                Text(w.name).lineLimit(1)
                if school.news.contains(w.id) { NewDot() }
                Spacer()
                w.label.font(.callout)
              }.frame(minHeight: 30).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }
      }.padding(12).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }
  }
  func setDue(_ task: CourseTask, _ date: Date?) {
    dating = nil
    let due: Any = date.map { Int($0.timeIntervalSince1970) as Any } ?? NSNull()
    school.act {
      do {
        _ = try await school.call("setDue", ["id": task.id, "due": due])
      } catch let e as SchoolError where e.status == 403 {
        // The template is gone, the copies are still there.
        for w in task.works { _ = try await school.call("setDue", ["id": w.id.uuidString.lowercased(), "due": due]) }
      }
      try await school.sync(m)
    }
  }
}

struct NewDot: View {
  var body: some View {
    Circle().fill(Color.red).frame(width: 8, height: 8).accessibilityLabel("Neu")
  }
}
