import SwiftUI

// The account on the server: sign in, what the licence contains, sign out. Everything else works without it.
struct SignIn: View {
  @ObservedObject var m: Board
  @ObservedObject var school: School
  let done: () -> Void
  @State private var login = ""
  @State private var password = ""
  @State private var address: String
  @State private var other: Bool
  @State private var asked: String
  @State private var signup: Bool?  // Whether new accounts are possible. Unknown offline and before 1.0.
  @State private var choosing: Bool  // First start: no contact with the server before a choice.
  @FocusState private var typing: Bool
  @AppStorage("NWAngemeldetBleiben") private var stay = true
  init(m: Board, school: School, signup: Bool? = nil, done: @escaping () -> Void) {
    self.m = m
    self.school = school
    self.done = done
    _address = State(initialValue: school.server)
    _other = State(initialValue: school.server != School.home)
    _asked = State(initialValue: school.server)
    _signup = State(initialValue: signup)
    _choosing = State(initialValue: m.fresh)
  }
  private var server: String {
    var s = address.trimmingCharacters(in: .whitespacesAndNewlines)
    while s.hasSuffix("/") { s.removeLast() }
    return s.isEmpty ? School.home : s
  }
  var body: some View {
    ScrollView {
      Group { if choosing { choice } else { form } }.textFieldStyle(.roundedBorder).controlSize(.large).accountCard()
    }.defaultScrollAnchor(.center)
  }
  private var choice: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Willkommen bei Notizwerk").font(.title.bold())
      Text("Alle Werkzeuge gehen ohne Konto. Mit einem Konto sind deine Hefte auf mehreren Geräten gleich. Anmelden kannst du dich auch später unter „Konto“.")
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      Button("Nur auf diesem Gerät") { done() }.buttonStyle(.borderedProminent)
      Button("Anmelden …") { choosing = false }
    }
  }
  private var form: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Mit Konto anmelden").font(.title.bold())
      Text(
        "Damit gleichst du eigene Hefte zwischen deinen Geräten ab und erreichst deine Kurse. Ohne Konto bleibt alles auf diesem Gerät."
      ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      TextField("E-Mail oder Benutzername", text: $login).textContentType(.username).plainEntry(.email)
      SecureField("Passwort", text: $password).textContentType(.password)
      Toggle("Auf diesem Gerät angemeldet bleiben", isOn: $stay)
        .help("Nur auf eigenen Geräten einschalten. Der Zugang liegt im Schlüsselbund.")
      HStack(spacing: 16) {
        Button("Anmelden") { signIn() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        if signup == true, asked == server, let url = URL(string: server + "/registrieren") {
          Link("Konto erstellen", destination: url)
        }
      }
      if signup == false && asked == server {
        Text("Die Anmeldung ist noch nicht geöffnet.").font(.callout).foregroundStyle(.secondary)
      }
      DisclosureGroup("Anderer Server …", isExpanded: $other) {
        TextField(School.home, text: $address).plainEntry(.web).focused($typing)
          .accessibilityLabel("Serveradresse").padding(.top, 6).padding(1)  // The group cuts off the border.
      }
      Divider()
      Button("Nur auf diesem Gerät") { done() }
    }.onChange(of: typing) { _, now in if !now { asked = server } }
      .task(id: asked) {
        // Its own connection: asking must not touch the saved access.
        let there = School()
        there.server = asked
        if let d = try? await there.call("site") { signup = d["signup"] as? Bool }
      }
  }
  private func signIn() {
    let old = school.server
    school.run {
      defer { password = "" }
      school.server = server
      do {
        let result = try await school.call(
          "login", ["login": login.trimmingCharacters(in: .whitespacesAndNewlines), "password": password])
        guard let u = result["user"] as? JSON else { throw SchoolError("Konto fehlt") }
        if u["reset"] as? Bool == true {
          _ = try await school.call("logout")
          throw SchoolError("Bitte das Startpasswort zuerst im Browser ändern.")
        }
        school.take(result)
      } catch {
        school.server = old  // The access that was saved belongs to this address.
        throw error
      }
      UserDefaults.standard.set(school.server, forKey: "Kursserver")
      await school.remember(stay)
      do { try await school.sync(m, all: true) } catch {
        if school.courses.isEmpty && !SchoolError.refused(error) { school.reset() }
        throw error
      }
    }
  }
}

struct AccountPanel: View {
  @ObservedObject var school: School
  let syncBooks: () -> Void
  @Environment(\.scenePhase) private var phase
  private var org: JSON? { school.user["org"] as? JSON }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 2) {
          Text(school.user.text("name")).font(.title.bold())
          Text(school.user.text("login")).foregroundStyle(.secondary).textSelection(.enabled)
        }
        SwiftUI.Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 8) {
          if let org { row("Einrichtung", org.text("title")) }
          if !school.license.isEmpty {
            row("Tarif", plan)
            row("Hefte", school.booksText)
            row("Speicher", storage)
          }
          row("Server", school.server)
        }
        if school.booksFull {
          Text("Weitere Hefte lassen sich nicht einschalten. Eingeschaltete gleichen weiter ab.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        Divider()
        Button("Hefte abgleichen …", action: syncBooks).buttonStyle(.borderedProminent)
        HStack(spacing: 16) {
          // Servers before 1.0 have neither page.
          if school.license.isEmpty {
            link("Im Browser öffnen", "")
          } else {
            link("Konto verwalten", "/konto")
            if school.user["operator"] as? Bool == true {
              link("Verwaltung", "/verwaltung")
            } else if school.user.text("role") == "admin" {
              link("Verwaltung", "/")
            }
          }
          Spacer()
          Button("Abmelden") { signOut() }
        }
      }.controlSize(.large).accountCard()
    }.defaultScrollAnchor(.center)
      // Also after coming back from the browser.
      .task(id: phase) { await school.renew() }
  }
  @ViewBuilder private func link(_ title: String, _ path: String) -> some View {
    if let url = URL(string: school.server + path) { Link(title, destination: url) }
  }
  private func row(_ title: String, _ value: String) -> some View {
    GridRow {
      Text(title).foregroundStyle(.secondary)
      Text(value).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
    }
  }
  private var plan: String {
    let l = school.license
    let until = l.number("until") ?? 0
    let state = ["trial": "Testphase", "past_due": "Zahlung offen", "ended": "abgelaufen"][l.text("state")]
    let end = until > 0 && l.text("state") != "ended"
      ? "bis " + Date(timeIntervalSince1970: until).formatted(date: .numeric, time: .omitted) : nil
    return [l.text("title"), state, end].compactMap { $0 }.joined(separator: " · ")
  }
  private var storage: String {
    let used = School.size(school.license.number("used") ?? 0)
    return school.license.number("storage").map { used + " von " + School.size($0) } ?? used
  }
  private func signOut() {
    school.run {
      let device = school.device
      defer {
        school.reset()
        school.session.invalidateAndCancel()
        school.session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
      }
      DeviceKey.write(school.server, nil)
      school.device = nil
      if let device { _ = try? await school.call("unlinkDevice", ["id": device]) }
      _ = try await school.call("logout")
    }
  }
}

// Shown next to a switch the licence does not contain.
struct NotIncluded: View {
  var body: some View { Label(School.missing, systemImage: "lock").font(.caption).foregroundStyle(.secondary) }
}

enum EntryKind { case email, web }
extension View {
  // Names and addresses: nothing is capitalised or corrected.
  func plainEntry(_ kind: EntryKind) -> some View {
    #if os(macOS)
      autocorrectionDisabled()
    #else
      autocorrectionDisabled().textInputAutocapitalization(.never).keyboardType(kind == .email ? .emailAddress : .URL)
    #endif
  }
  fileprivate func accountCard() -> some View {
    padding(32).frame(maxWidth: 480, alignment: .leading)
      .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
      .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.accentColor.opacity(0.2)))
      .padding(24).frame(maxWidth: .infinity)
  }
}
