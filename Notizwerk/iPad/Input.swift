import SwiftUI
import UIKit

// Apple Pencil, fingers and trackpad drive the same mouse functions as on the Mac.
// Two fingers always move and zoom. Once a pencil was used, a single finger moves the page
// while a drawing tool is active, so a resting hand leaves no marks.
final class PadInput: NSObject, UIPencilInteractionDelegate, UIGestureRecognizerDelegate {
  static let key = "FingerZeichnet"
  static var fingerDraws: Bool {
    get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    set { UserDefaults.standard.set(newValue, forKey: key) }
  }
  private static var pencilSeen: Bool {
    get { UserDefaults.standard.bool(forKey: "StiftErkannt") }
    set { UserDefaults.standard.set(newValue, forKey: "StiftErkannt") }
  }
  unowned let canvas: Canvas
  private var active: UITouch?  // Touch that acts as the mouse.
  private var pressed = false  // mouseDown was sent for it.
  private var origin = CGPoint.zero
  private var fingers = [UITouch]()
  private var pan: UITouch?
  init(_ c: Canvas) {
    canvas = c
    super.init()
    c.isMultipleTouchEnabled = true
    c.accessibilityIdentifier = "Zeichenfläche"
    c.accessibilityLabel = "Zeichenfläche"
    let pencil = UIPencilInteraction()
    pencil.delegate = self
    c.addInteraction(pencil)
    let wheel = UIPanGestureRecognizer(target: self, action: #selector(scroll))
    wheel.allowedScrollTypesMask = .all
    wheel.allowedTouchTypes = []
    c.addGestureRecognizer(wheel)
  }
  private var m: Board { canvas.m }
  private var drawing: Bool {
    !m.reading.picking && ![Tool.select, .text, .hand, .laser, .pipette, .bucket, .frame].contains(m.tool)
  }

  private func event(_ t: UITouch, at p: CGPoint? = nil) -> NSEvent {
    var pressure: Float?
    if t.type == .pencil {
      let force = t.maximumPossibleForce > 0 ? t.force / t.maximumPossibleForce : 0.35
      pressure = Float(pow(max(0, min(1, force)), 0.6))
    }
    return NSEvent(
      at: canvas.convert(p ?? t.preciseLocation(in: canvas), to: nil), clicks: t.tapCount,
      pressure: pressure, flags: flags)
  }
  var flags: NSEvent.ModifierFlags = []
  private func note(_ e: UIEvent?) {
    flags = []
    guard let f = e?.modifierFlags else { return }
    if f.contains(.shift) { flags.insert(.shift) }
    if f.contains(.alternate) { flags.insert(.option) }
    if f.contains(.command) { flags.insert(.command) }
  }

  func began(_ touches: Set<UITouch>, _ e: UIEvent?) {
    note(e)
    for t in touches {
      if t.type == .pencil {
        if !Self.pencilSeen {
          Self.pencilSeen = true
          Self.fingerDraws = false
        }
        cancel()
        fingers = []
        pan = nil
        active = t
        pressed = true
        canvas.mouseDown(with: event(t))
        continue
      }
      // The hand rests on the screen while the pencil writes.
      if active?.type == .pencil { continue }
      if t.type == .direct { fingers.append(t) }
      if fingers.count == 2 {
        cancel()
        pan = nil
        m.panBegan()
      } else if fingers.count < 2 {
        if t.type == .direct && drawing && !Self.fingerDraws {
          pan = t
          m.panBegan()
        } else {
          active = t
          pressed = false
          origin = t.preciseLocation(in: canvas)
        }
      }
    }
  }
  func moved(_ touches: Set<UITouch>, _ e: UIEvent?) {
    note(e)
    if fingers.count >= 2 {
      let (a, b) = (fingers[0], fingers[1])
      guard touches.contains(a) || touches.contains(b) else { return }
      let (p, q) = (a.location(in: canvas), b.location(in: canvas))
      let (r, s) = (a.previousLocation(in: canvas), b.previousLocation(in: canvas))
      let mid = CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)
      shift(mid.x - (r.x + s.x) / 2, mid.y - (r.y + s.y) / 2)
      let before = hypot(r.x - s.x, r.y - s.y)
      if before > 10 { m.zoom(hypot(p.x - q.x, p.y - q.y) / before, at: mid) }
      return
    }
    if let t = pan, touches.contains(t) {
      let (p, q) = (t.location(in: canvas), t.previousLocation(in: canvas))
      shift(p.x - q.x, p.y - q.y)
      return
    }
    guard let t = active, touches.contains(t) else { return }
    if !pressed {
      let p = t.preciseLocation(in: canvas)
      guard hypot(p.x - origin.x, p.y - origin.y) > 6 else { return }
      press(t)
    }
    for part in e?.coalescedTouches(for: t) ?? [t] { canvas.mouseDragged(with: event(part)) }
  }
  func ended(_ touches: Set<UITouch>, _ e: UIEvent?) {
    note(e)
    if let t = active, touches.contains(t) {
      if !pressed { press(t) }
      canvas.mouseUp(with: event(t))
      active = nil
      pressed = false
    }
    drop(touches)
  }
  func cancelled(_ touches: Set<UITouch>) {
    if let t = active, touches.contains(t) { cancel() }
    drop(touches)
  }
  private func press(_ t: UITouch) {
    pressed = true
    canvas.mouseDown(with: event(t, at: origin))
  }
  private func drop(_ touches: Set<UITouch>) {
    if let t = pan, touches.contains(t) {
      pan = nil
      m.panEnded()
      if t.phase == .ended, t.tapCount == 1 { m.tapTitle(canvas.world(t.location(in: canvas))) }
    }
    if fingers.contains(where: touches.contains) {
      // Remaining fingers of a zoom must not start to draw.
      if fingers.count >= 2 { m.panEnded() }
      fingers = fingers.filter { !touches.contains($0) }
    }
  }
  private func cancel() {
    if active != nil && pressed { canvas.cancelInput() }
    active = nil
    pressed = false
  }
  private func shift(_ dx: CGFloat, _ dy: CGFloat) {
    m.pan(dx, dy)
    canvas.needsDisplay = true
  }
  @objc private func scroll(_ g: UIPanGestureRecognizer) {
    if g.state == .began { m.panBegan() }
    defer { if g.state == .ended { m.panEnded() } }
    let d = g.translation(in: canvas)
    g.setTranslation(.zero, in: canvas)
    if g.modifierFlags.contains(.command) {
      m.zoom(exp(min(0.65, max(-0.65, d.y * 0.012))), at: g.location(in: canvas))
    } else {
      shift(d.x, d.y)
    }
  }
  // Double tap on the pencil switches between eraser and the last tool.
  private var previous = Tool.pen
  func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
    if m.tool == .erase {
      m.chooseTool(previous)
    } else {
      previous = m.tool
      m.chooseTool(.erase)
    }
  }
}

extension Canvas {
  func sample(at p: CGPoint) -> NSColor? {
    var pixel = [UInt8](repeating: 0, count: 4)
    guard
      let c = CGContext(
        data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    c.translateBy(x: 0, y: 1)
    c.scaleBy(x: 1, y: -1)
    c.translateBy(x: -floor(p.x), y: -floor(p.y))
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    paintContent(c, forClass: true)
    return withExtendedLifetime(c) {
      NSColor(
        red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
        blue: CGFloat(pixel[2]) / 255, alpha: 1)
    }
  }
  override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { input.began(t, e) }
  override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) { input.moved(t, e) }
  override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { input.ended(t, e) }
  override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { input.cancelled(t) }
  // The canvas takes no text. Without this a menu opened over it can bring up the keyboard.
  override var inputView: UIView? { UIView() }
  override func copy(_ sender: Any?) { copySelection() }
  override func cut(_ sender: Any?) {
    copySelection()
    m.delete()
  }
  override func paste(_ sender: Any?) { m.paste() }
  override func pressesBegan(_ presses: Set<UIPress>, with e: UIPressesEvent?) {
    guard let key = presses.first?.key,
      key.modifierFlags.intersection([.command, .control, .alternate]).isEmpty
    else {
      super.pressesBegan(presses, with: e)
      return
    }
    let shift = key.modifierFlags.contains(.shift)
    let step = shift ? 10.0 : 1.0
    switch key.keyCode {
    case .keyboardLeftArrow where !m.selection.isEmpty: m.nudge(-step, 0)
    case .keyboardRightArrow where !m.selection.isEmpty: m.nudge(step, 0)
    case .keyboardUpArrow where !m.selection.isEmpty: m.nudge(0, -step)
    case .keyboardDownArrow where !m.selection.isEmpty: m.nudge(0, step)
    case .keyboardDeleteOrBackspace, .keyboardDeleteForward:
      if !m.selection.isEmpty { m.delete() }
    case .keyboardEscape: escape()
    default:
      if shift && key.charactersIgnoringModifiers.lowercased() == "b" {
        m.toggleStudio()
      } else if let t = Canvas.shortcuts[key.charactersIgnoringModifiers] {
        m.tool = t
      } else {
        super.pressesBegan(presses, with: e)
      }
    }
  }
}
