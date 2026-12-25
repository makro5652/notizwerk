import SwiftUI

extension Board {
  var editingID: UUID? { writing?.item.id ?? spreadsheet?.original.id }
  var editingInline: Bool { editingID != nil }
  func performUndo(_ redo: Bool) {
    if let w = writing, let undo = w.view.undoManager, redo ? undo.canRedo : undo.canUndo {
      if redo { undo.redo() } else { undo.undo() }
      return
    }
    if let editor = canvas?.window?.firstResponder as? NSTextView, let undo = editor.undoManager,
      redo ? undo.canRedo : undo.canUndo
    {
      if redo { undo.redo() } else { undo.undo() }
      return
    }
    undo(redo)
  }
  func attachInline(_ obj: Item, _ content: NSView, _ origin: CGPoint) {
    annotationID = nil
    selection = []
    // Writing with the text tool goes on: the next click starts the next block.
    if tool != .text || writing == nil { tool = .select }
    ribbon = "Start"
    focusMode = false
    inlineCheckpoint = false
    let host = GridDocument()
    inlineOrigin = origin
    inlineUnit = CGSize(width: obj.sx ?? 1, height: obj.sy ?? 1)
    inlineAngle = writing == nil ? 0 : obj.angle ?? 0
    // A text block lets the paper shine through, as it will when drawn.
    if writing == nil { host.outline(1, NSColor(hex: "007D74"), fill: .white) }
    host.addSubview(content)
    inlineHost = host
    canvas?.addSubview(host)
    positionInline()
  }
  func positionInline() {
    guard let host = inlineHost, let child = host.subviews.first else { return }
    let size = child.frame.size
    let width = max(1, size.width * scale * abs(inlineUnit.width))
    let height = max(1, size.height * scale * abs(inlineUnit.height))
    var center = CGPoint(x: offset.x + inlineOrigin.x * scale, y: offset.y + inlineOrigin.y * scale)
    if writing == nil {
      // Tables: the origin is the top left corner, unturned.
      center.x += width / 2
      center.y += height / 2
    } else {
      // Mirrored blocks are written unmirrored in the same place.
      let half = CGPoint(x: inlineUnit.width < 0 ? -width / 2 : width / 2, y: inlineUnit.height < 0 ? -height / 2 : height / 2)
        .applying(CGAffineTransform(rotationAngle: inlineAngle))
      center.x += half.x
      center.y += half.y
    }
    host.fit(CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height), content: size, angle: inlineAngle)
    updateTextBar()
  }
  func expose(_ part: CGRect) {
    guard let canvas, let host = inlineHost else { return }
    let r = host.convert(part, to: canvas)
    var v = canvas.bounds.insetBy(dx: 25, dy: 24)
    v.origin.y += canvas.coveredTop
    v.size.height = max(40, v.height - canvas.coveredTop - canvas.coveredBottom)
    var dx = 0.0
    var dy = 0.0
    if r.maxX > v.maxX { dx = v.maxX - r.maxX }
    if r.minX + dx < v.minX { dx = v.minX - r.minX }
    if r.maxY > v.maxY { dy = v.maxY - r.maxY }
    if r.minY + dy < v.minY { dy = v.minY - r.minY }
    if dx != 0 || dy != 0 {
      offset = CGPoint(x: offset.x + dx, y: offset.y + dy)
      positionInline()
    }
  }
  func exposeEditor() {
    if let s = spreadsheet {
      expose(s.fields[s.row][s.column].frame)
    } else if let w = writing {
      expose(w.view.bounds)
    }
  }
  func beginWord(_ source: Item) {
    finishInline()
    if readOnly { return refuse() }
    let fresh = !page.items.contains { $0.id == source.id }
    var t = fresh ? newItem(source) : source
    if fresh && page.paper != .free {
      t.box.origin.x = min(max(0, t.box.minX), page.paper.size.width - 85)
      t.textWidth = max(70, min(410, page.paper.size.width - t.box.minX - 6))
    }
    let w = WordSession(t)
    w.board = self
    if let width = t.textWidth { w.width = width }
    w.view.isVerticallyResizable = false
    w.view.frame = CGRect(x: 0, y: 0, width: w.width, height: 48)
    w.view.drawsBackground = false
    w.view.backgroundColor = .clear
    let start = t.textOrigin
    writing = w
    w.read = { [weak self] in self?.readAloud() }
    attachInline(t, w.view, start)
    w.changed = { [weak self] in self?.syncWord() }
    w.finish = { [weak self] in self?.finishInline() }
    if fresh && !t.value.isEmpty { syncWord() } else { layoutWord(w) }
    DispatchQueue.main.async { [weak self, weak w] in
      guard let self, let w, self.writing === w else { return }
      self.expose(w.view.bounds)
      w.focus()
    }
  }
  func wordCaret(at p: CGPoint, item: Item, word: Bool) {
    guard let w = writing else { return }
    // The editor is not mirrored.
    var shown = item
    if (item.sx ?? 1) < 0 || (item.sy ?? 1) < 0 {
      shown.sx = abs(item.sx ?? 1)
      shown.sy = abs(item.sy ?? 1)
      shown.pin(item.textOrigin)
    }
    let local = p.applying(shown.transform.inverted())
    let v = w.view
    let index = v.characterIndexForInsertion(
      at: CGPoint(x: local.x - shown.box.minX, y: local.y - shown.box.minY))
    guard index <= v.string.utf16.count else { return }
    v.setSelectedRange(NSRange(location: index, length: 0))
    if word && index < v.string.utf16.count { v.selectWord(nil) }
  }
  func layoutWord(_ w: WordSession) {
    let view = w.view
    view.textContainer?.containerSize = CGSize(
      width: w.width, height: CGFloat.greatestFiniteMagnitude)
    if let layout = view.layoutManager, let text = view.textContainer {
      layout.ensureLayout(for: text)
      let h = max(46, ceil(layout.usedRect(for: text).height) + max(15, w.size * 1.45))
      view.frame.size = CGSize(width: w.width, height: h)
    }
    positionInline()
  }
  func syncWord() {
    guard let w = writing, !dismissing else { return }
    layoutWord(w)
    do {
      let t = try w.result()
      if t.value.isEmpty && !inlineCheckpoint && !page.items.contains(where: { $0.id == t.id }) {
        return
      }
      persistInline(t)
    } catch { self.error = error.localizedDescription }
  }
  func beginTable(_ source: Item) {
    finishInline()
    let fresh = !page.items.contains { $0.id == source.id }
    var t = fresh ? newItem(source) : source
    if fresh {
      if let grid = t.cells { grid.apply(to: &t) }
      if page.paper != .free {
        t.box.origin.x = max(10, min(t.box.minX, page.paper.size.width - t.box.width - 10))
        t.box.origin.y = max(10, min(t.box.minY, page.paper.size.height - t.box.height - 10))
      }
    }
    let s = GridSession(t, at: activeCell)
    spreadsheet = s
    s.read = { [weak self] in self?.readAloud() }
    s.scroll.documentView = nil
    let x = t.box.midX - (t.box.width / 2 + 40) * abs(t.sx ?? 1)
    let y = t.box.midY - (t.box.height / 2 + 32) * abs(t.sy ?? 1)
    attachInline(t, s.document, CGPoint(x: x, y: y))
    s.changed = { [weak self] in self?.syncGrid() }
    s.reveal = { [weak self] r in self?.expose(r) }
    s.finish = { [weak self] in self?.finishInline() }
    if fresh { persistInline(t) }
    DispatchQueue.main.async { [weak self, weak s] in
      guard let self, let s, self.spreadsheet === s else { return }
      self.expose(s.document.bounds)
      s.focus()
    }
  }
  func syncGrid() {
    guard let s = spreadsheet, !dismissing else { return }
    var t = s.original
    s.grid.apply(to: &t)
    persistInline(t)
    positionInline()
  }
  func persistInline(_ item: Item) {
    guard !dismissing else { return }
    if !inlineCheckpoint {
      checkpoint()
      inlineCheckpoint = true
    }
    var s = page
    if let i = s.items.firstIndex(where: { $0.id == item.id }) {
      s.items[i] = item
    } else {
      s.items.append(item)
      s.off?.removeAll { $0 == item.layer }
    }
    page = s
    changed()
  }
  func finishInline() {
    guard editingInline, !dismissing else { return }
    dismissing = true
    let id = editingID
    let title = writing?.item.role == Heading.title
    let empty = !title && writing?.view.string.allSatisfy { $0.isWhitespace } == true
    writing?.changed = nil
    spreadsheet?.changed = nil
    if let canvas { canvas.window?.makeFirstResponder(canvas) }
    inlineHost?.removeFromSuperview()
    inlineHost = nil
    writing = nil
    spreadsheet = nil
    if empty && inlineCheckpoint {
      page.items.removeAll { $0.id == id }
      changed()
    }
    let back = beforeTitle
    beforeTitle = nil
    if let back, tool == .select {
      tool = back.tool
      ribbon = back.ribbon
    } else if tool == .select, let id, page.items.contains(where: { $0.id == id }) { selection = [id] }
    updateTextBar()
    inlineCheckpoint = false
    dismissing = false
    if title { nameFromTitle() }
    canvas?.needsDisplay = true
  }
}
