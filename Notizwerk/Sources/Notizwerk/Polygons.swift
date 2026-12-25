import SwiftUI

enum Polygons {
  static func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }
  static func regular(_ n: Int, _ center: CGPoint, _ radius: Double, _ phase: Double) -> [CGPoint] {
    let result = (0..<n).map { i -> CGPoint in
      let angle = phase + 2 * Double.pi * Double(i) / Double(n)
      return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
    }
    return result + [result[0]]
  }
  static func outline(_ n: Int, _ a: CGPoint, _ b: CGPoint, _ style: Ink) -> Item {
    let radius = distance(a, b)
    let phase = n == 4 ? Double.pi / 4 : n == 6 ? 0.0 : -Double.pi / 2
    var angle = phase
    if radius > 4 {
      let step = Double.pi / 12
      angle = ((atan2(b.y - a.y, b.x - a.x) - phase) / step).rounded() * step + phase
    }
    var t = Item(kind: .line, ink: style, points: regular(n, a, radius > 4 ? radius : 60, angle))
    t.ink.enabled = false
    t.finish()
    return t
  }
  static func simplify(_ points: [CGPoint], _ epsilon: Double, _ depth: Int = 0) -> [CGPoint] {
    let a = points.first!
    let b = points.last!
    if points.count <= 2 || depth >= 8 { return [a, b] }
    let dx = b.x - a.x
    let dy = b.y - a.y
    var best = epsilon
    var index = 0
    for (i, p) in points.enumerated() {
      let dist = abs((p.x - a.x) * dy - (p.y - a.y) * dx) / max(0.00001, hypot(dx, dy))
      if dist > best {
        index = i
        best = dist
      }
    }
    if index == 0 { return [a, b] }
    return Array(simplify(Array(points[...index]), epsilon, depth + 1).dropLast())
      + simplify(Array(points[index...]), epsilon, depth + 1)
  }
  static func detect(_ p: [CGPoint]) -> [CGPoint]? {
    guard p.count >= 4 else { return nil }
    func farthest(_ base: CGPoint) -> Int {
      p.indices.max { distance(p[$0], base) < distance(p[$1], base) }!
    }
    let a = farthest(p[0])
    let b = farthest(p[a])
    let diameter = distance(p[a], p[b])
    guard diameter > 16, distance(p.first!, p.last!) < diameter * 0.22 else { return nil }
    let lo = min(a, b)
    let hi = max(a, b)
    let eps = diameter * 0.052
    var corners =
      Array(simplify(Array(p[lo...hi]), eps).dropLast())
      + simplify(Array(p[hi...]) + Array(p[...lo]), eps).dropLast()
    while corners.count > 3 {
      let n = corners.count
      guard
        let i = corners.indices.first(where: { i in
          let a = corners[(i + n - 1) % n]
          let b = corners[i]
          let c = corners[(i + 1) % n]
          return distance(a, b) < diameter * 0.10
            || abs((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) / max(1, distance(a, c))
              < eps
        })
      else { break }
      corners.remove(at: i)
    }
    let n = corners.count
    guard (3...6).contains(n) else { return nil }
    var area = 0.0
    for i in 0..<n {
      let a = corners[i]
      let b = corners[(i + 1) % n]
      area += a.x * b.y - b.x * a.y
    }
    guard abs(area) > 0.15 * diameter * diameter else { return nil }
    if area < 0 { corners.reverse() }
    let center = CGPoint(
      x: corners.map { $0.x }.reduce(0, +) / Double(n),
      y: corners.map { $0.y }.reduce(0, +) / Double(n))
    var x = 0.0
    var y = 0.0
    for (i, q) in corners.enumerated() {
      let a = 2 * Double.pi * Double(i) / Double(n)
      let dx = q.x - center.x
      let dy = q.y - center.y
      x += dx * cos(a) + dy * sin(a)
      y += dy * cos(a) - dx * sin(a)
    }
    var phase = atan2(y, x)
    let snap = Double.pi / 12
    if abs(phase - (phase / snap).rounded() * snap) < 0.11 {
      phase = (phase / snap).rounded() * snap
    }
    let fitted = regular(n, center, hypot(x, y) / Double(n), phase)
    let error = zip(corners, fitted).map { distance($0, $1) }.max() ?? 1
    if error < diameter * (n == 6 ? 0.155 : 0.095) { return fitted }
    if n == 4 {
      let a = corners[0]
      let b = corners[1]
      let d = corners[3]
      let angle = atan2(b.y - a.y, b.x - a.x)
      let w = (distance(a, b) + distance(d, corners[2])) / 4
      let h = (distance(a, d) + distance(b, corners[2])) / 4
      let matrix = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle)
      let rect = CGRect(x: -w, y: -h, width: 2 * w, height: 2 * h).corners.map {
        $0.applying(matrix)
      }
      if zip(corners, rect).allSatisfy({ distance($0, $1) < diameter * 0.07 }) {
        return rect + [rect[0]]
      }
    }
    return corners + [corners[0]]
  }
}
