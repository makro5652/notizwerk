import AVFoundation
import SwiftUI

struct AudioControls: View {
  @ObservedObject var m: Board
  let player: AVAudioPlayer
  func time(_ value: Double) -> String {
    String(format: "%d:%02d", Int(value) / 60, Int(value) % 60)
  }
  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.2)) { _ in
      HStack {
        Text(time(player.currentTime)).monospacedDigit()
        Slider(
          value: Binding(get: { player.currentTime }, set: { player.currentTime = $0 }),
          in: 0...max(player.duration, 0.01)
        ).frame(width: 125)
        Text(time(player.duration)).monospacedDigit()
      }
    }
  }
}
struct LessonClock: View {
  // Kompakt shows the clock only while it runs or after it was asked for.
  var ask: Binding<Bool>? = nil
  @State private var deadline: Date?
  @State private var seconds = 300
  @State private var configure = false
  var body: some View {
    // The stack stays in the hierarchy while the clock is hidden, so the handlers still run.
    HStack(spacing: 0) { clock }
      .onChange(of: ask?.wrappedValue, initial: true) { _, asked in
        // The button must be on screen before its popover can open.
        if asked == true { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { configure = true } }
      }
      .onChange(of: configure) { _, open in if !open { ask?.wrappedValue = false } }
  }
  var clock: some View {
    TimelineView(.periodic(from: .now, by: 1)) { ctx in
      let left = deadline.map { max(0, Int(ceil($0.timeIntervalSince(ctx.date)))) } ?? seconds
      if ask == nil || ask?.wrappedValue == true || deadline != nil || configure {
        Button {
          configure.toggle()
        } label: {
          Label(String(format: "%02d:%02d", left / 60, left % 60), systemImage: "timer")
            .monospacedDigit().foregroundStyle(left == 0 ? Color.red : Color.primary)
            .padding(.horizontal, ask == nil ? 0 : 8).frame(minHeight: ask == nil ? nil : 44)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).help("Unterrichtstimer").popover(isPresented: $configure) {
          VStack(spacing: 14) {
            Text("Unterrichtstimer").font(.headline)
            HStack {
              ForEach([1, 3, 5, 10, 15], id: \.self) { n in
                Button("\(n) min") {
                  deadline = nil
                  seconds = n * 60
                }
              }
            }
            HStack {
              Button(deadline == nil ? "Start" : "Pause") {
                if deadline == nil {
                  if seconds == 0 { seconds = 300 }
                  deadline = Date().addingTimeInterval(Double(seconds))
                  configure = false
                } else {
                  seconds = left
                  deadline = nil
                }
              }.buttonStyle(.borderedProminent)
              Button("Zurücksetzen") {
                deadline = nil
                seconds = 300
              }
            }
          }.padding()
        }
      }
    }
  }
}
