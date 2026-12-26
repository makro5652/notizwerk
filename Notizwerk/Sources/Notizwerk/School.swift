import PDFKit
import SwiftUI

typealias JSON = [String: Any]
extension Dictionary where Key == String, Value == Any {
  func text(_ key: String) -> String { self[key] as? String ?? "" }
  func rows(_ key: String) -> [JSON] { self[key] as? [JSON] ?? [] }
  func number(_ key: String) -> Double? { (self[key] as? NSNumber)?.doubleValue }
}
struct SchoolError: LocalizedError {
  var errorDescription: String?
  var status = 0
  init(_ message: String, status: Int = 0) {
    errorDescription = message
    self.status = status
  }
  // The licence does not allow it. Trying again changes nothing.
  static func refused(_ error: Error) -> Bool { (error as? SchoolError)?.status == 402 }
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
  static let home = "https://notizwerk.clawclaw.cloud"
  static let missing = "Nicht in deinem Tarif enthalten"
  // Address of the last sign-in. Without one the app never contacts a server by itself.
  static var saved: String? { UserDefaults.standard.string(forKey: "Kursserver") }
  @Published var server = School.saved ?? School.home
  @Published var user = JSON()
  @Published var license = JSON()  // Empty with a server before 1.0: nothing is restricted.
  var refused = [UUID: String]()  // Course pages and sections the licence does not allow to send.
  var halted = false  // Not even fetching is allowed. Until the user asks for it or comes back.
  @Published var courses = [JSON]()
  @Published var details = [String: JSON]()
  @Published var cid = ""
  var detail: JSON { details[cid] ?? [:] }
  // Derived from details, see CourseTasks.swift.
  @Published var overview = [String: Overview]()
  @Published var news = Set<UUID>()
  var unseen = Set<UUID>()  // Opened, not yet reported.
  @Published var modern: Bool?  // False for a server before 0.19.
  var rounds = 0
  var waiting: String?
  var device: String?  // This device in the list of the account.
  var signatures = [UUID: (Sheet, String)]()
  @Published var notice = ""
  @Published var busy = false
  var session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
  var teacher: Bool { user.text("role") != "student" }
  // Private people belong to no organisation and share their own notebooks.
  var mayShare: Bool { teacher || user["org"] is NSNull }
  func allows(_ feature: String) -> Bool { (license["features"] as? [String])?.contains(feature) ?? true }
  var booksFull: Bool { license.number("books").map { (license.number("booksUsed") ?? 0) >= $0 } ?? false }
  var booksText: String {
    let used = "\(Int(license.number("booksUsed") ?? 0))"
    return license.number("books").map { used + " von \(Int($0))" } ?? used + " · unbegrenzt"
  }
  static func size(_ bytes: Double) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
  func take(_ answer: JSON) {
    user = answer["user"] as? JSON ?? [:]
    license = answer["license"] as? JSON ?? [:]
  }
  func renew() async {
    guard !user.isEmpty, let d = try? await call("me"), !user.isEmpty,
      (d["user"] as? JSON)?.text("id") == user.text("id")
    else { return }
    take(d)
  }
  func call(_ op: String, _ args: JSON = [:]) async throws -> JSON {
    do { return try await request(op, args) } catch let e as SchoolError
      where e.status == 401 && !["login", "resume", "logout", "site"].contains(op)
    {
      // Sessions end after twelve hours, the access of the device does not.
      guard try await resume() else {
        reset()
        throw e
      }
      return try await request(op, args)
    }
  }
  private func request(_ op: String, _ args: JSON) async throws -> JSON {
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
    json["api"] = 2
    req.httpBody = try JSONSerialization.data(withJSONObject: json)
    let (bytes, response) = try await session.data(for: req)
    guard let obj = try JSONSerialization.jsonObject(with: bytes) as? JSON else {
      throw SchoolError("Serverantwort ungültig.")
    }
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    if status == 404 && ["", "Unbekannte Aktion."].contains(obj.text("error")) {
      throw SchoolError(Self.oldServer)
    }
    if let e = obj["error"] as? String { throw SchoolError(e, status: status) }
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
  func reset() {
    user = [:]
    license = [:]
    refused = [:]
    halted = false
    courses = []
    details = [:]
    cid = ""
    syncStatus = ""
    overview = [:]
    news = []
    unseen = []
    modern = nil
  }
}
