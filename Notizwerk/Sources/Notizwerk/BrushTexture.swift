import SwiftUI

// A smooth curve through the recorded points. Positions are addressed by segment, so the distance
// along the recorded points stays the measure for grain and patterns.
struct StrokeCurve {
  let points: [CGPoint]
  private let incoming: [CGVector], outgoing: [CGVector]
  init(_ pts: [CGPoint]) {
    points = pts
    var a = [CGVector](repeating: .zero, count: pts.count)
    var b = a
    for i in pts.indices {
      let p = pts[max(0, i - 1)], q = pts[i], r = pts[min(pts.count - 1, i + 1)]
      let d = hypot(q.x - p.x, q.y - p.y), e = hypot(r.x - q.x, r.y - q.y)
      let u = d > 0 ? CGVector(dx: (q.x - p.x) / d, dy: (q.y - p.y) / d) : .zero
      let v = e > 0 ? CGVector(dx: (r.x - q.x) / e, dy: (r.y - q.y) / e) : u
      a[i] = d > 0 ? u : v
      b[i] = v
      // Corners of shapes stay sharp. Tight loops of fast handwriting are still rounded.
      let turn = u.dx * v.dx + u.dy * v.dy
      if d > 0, e > 0, turn > 0.7 || (turn > 0 && max(d, e) < 16) {
        let t = CGVector(dx: (u.dx * e + v.dx * d) / (d + e), dy: (u.dy * e + v.dy * d) / (d + e))
        a[i] = t
        b[i] = t
      }
    }
    incoming = a
    outgoing = b
  }
  private func controls(_ i: Int) -> (CGPoint, CGPoint) {
    let (p, q) = (points[i - 1], points[i])
    let l = hypot(q.x - p.x, q.y - p.y) / 3
    return (
      CGPoint(x: p.x + outgoing[i - 1].dx * l, y: p.y + outgoing[i - 1].dy * l),
      CGPoint(x: q.x - incoming[i].dx * l, y: q.y - incoming[i].dy * l)
    )
  }
  // Position and direction on the segment that ends at point i.
  func at(_ i: Int, _ f: CGFloat) -> (p: CGPoint, angle: CGFloat) {
    let (p, q) = (points[i - 1], points[i])
    let (a, b) = controls(i)
    let g = 1 - f
    func mix(_ p: CGFloat, _ a: CGFloat, _ b: CGFloat, _ q: CGFloat) -> CGFloat {
      g * g * g * p + 3 * g * g * f * a + 3 * g * f * f * b + f * f * f * q
    }
    func slope(_ p: CGFloat, _ a: CGFloat, _ b: CGFloat, _ q: CGFloat) -> CGFloat {
      g * g * (a - p) + 2 * g * f * (b - a) + f * f * (q - b)
    }
    return (
      CGPoint(x: mix(p.x, a.x, b.x, q.x), y: mix(p.y, a.y, b.y, q.y)),
      atan2(slope(p.y, a.y, b.y, q.y), slope(p.x, a.x, b.x, q.x))
    )
  }
  // Pieces needed so that the segment looks round.
  func pieces(_ i: Int) -> Int {
    let (u, v) = (outgoing[i - 1], incoming[i])
    let turn = abs(atan2(u.dx * v.dy - u.dy * v.dx, u.dx * v.dx + u.dy * v.dy))
    return max(1, min(12, Int(ceil(turn / 0.14))))
  }
  var path: CGPath {
    let path = CGMutablePath()
    guard let first = points.first else { return path }
    path.move(to: first)
    for i in points.indices.dropFirst() {
      let (a, b) = controls(i)
      path.addCurve(to: points[i], control1: a, control2: b)
    }
    return path
  }
}

// Paper grain and soft dabs, computed once and shared by all strokes.
enum BrushTexture {
  static let side = 256
  private static let cache = NSCache<NSString, CGImage>()
  // Even distribution: a threshold of 0.4 covers exactly 40 percent of the area.
  private static func field(_ octaves: [(cells: Int, weight: Double)], seed: UInt64) -> [Float] {
    var random = seed
    func next() -> Double {
      random = random &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Double(random >> 40) / 16_777_216
    }
    var sum = [Double](repeating: 0, count: side * side)
    for (cells, weight) in octaves {
      let grid = (0..<cells * cells).map { _ in next() }
      let f = Double(cells) / Double(side)
      for y in 0..<side {
        for x in 0..<side {
          let (u, v) = (Double(x) * f, Double(y) * f)
          let (i, j) = (Int(u), Int(v))
          let (a, b) = (u - Double(i), v - Double(j))
          let (s, t) = (a * a * (3 - 2 * a), b * b * (3 - 2 * b))
          let (k, l) = ((i + 1) % cells, (j + 1) % cells)
          let top = grid[j * cells + i] * (1 - s) + grid[j * cells + k] * s
          let low = grid[l * cells + i] * (1 - s) + grid[l * cells + k] * s
          sum[y * side + x] += weight * (top * (1 - t) + low * t)
        }
      }
    }
    var result = [Float](repeating: 0, count: sum.count)
    for (rank, i) in sum.indices.sorted(by: { sum[$0] < sum[$1] }).enumerated() {
      result[i] = Float(rank) / Float(sum.count)
    }
    return result
  }
  private static let tooth = field([(256, 0.3), (128, 0.45), (32, 0.25)], seed: 7)
  private static let cloud = field([(8, 0.4), (20, 0.3), (64, 0.2), (256, 0.1)], seed: 11)

  private static func image(
    _ key: String, _ size: Int, _ color: (Double, Double, Double) = (0, 0, 0),
    _ alpha: (Int, Int) -> Double
  ) -> CGImage {
    if let image = cache.object(forKey: key as NSString) { return image }
    var bytes = [UInt8](repeating: 0, count: size * size * 4)
    for y in 0..<size {
      for x in 0..<size {
        let a = min(1, max(0, alpha(x, y)))
        let i = (y * size + x) * 4
        bytes[i] = UInt8(color.0 * a * 255)
        bytes[i + 1] = UInt8(color.1 * a * 255)
        bytes[i + 2] = UInt8(color.2 * a * 255)
        bytes[i + 3] = UInt8(a * 255)
      }
    }
    let image = CGImage(
      width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: true,
      intent: .defaultIntent)!
    cache.setObject(image, forKey: key as NSString)
    return image
  }
  // Paper that takes colour on the given share of its surface.
  static func paper(_ coverage: CGFloat) -> CGImage {
    let step = Int((min(1, max(0, coverage)) * 40).rounded())
    let level = Double(step) / 40 * 1.16 - 0.08
    return image("p\(step)", side) { x, y in (level - Double(tooth[y * side + x])) / 0.16 + 0.5 }
  }
  // Pigment that dried unevenly.
  static func pigment(_ strength: CGFloat) -> CGImage {
    let step = Int((min(1, max(0, strength)) * 20).rounded())
    return image("w\(step)", side) { x, y in
      1 - Double(step) / 20 * 0.62 * Double(cloud[y * side + x])
    }
  }
  static func dab(_ color: (Double, Double, Double)) -> CGImage {
    image("d\(Int(color.0 * 255)),\(Int(color.1 * 255)),\(Int(color.2 * 255))", 128, color) { x, y in
      let d = hypot(Double(x) - 63.5, Double(y) - 63.5) / 63.5
      return d >= 1 ? 0 : (exp(-3.2 * d * d) - exp(-3.2)) / (1 - exp(-3.2))
    }
  }
  static func rgb(_ hex: String) -> (Double, Double, Double) {
    let x = Int(hex, radix: 16) ?? 0
    return (Double(x >> 16 & 255) / 255, Double(x >> 8 & 255) / 255, Double(x & 255) / 255)
  }
}
