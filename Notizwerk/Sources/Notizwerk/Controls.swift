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
  @State private var deadline: Date?
  @State private var seconds = 300
  @State private var configure = false
  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { ctx in
      let left = deadline.map { max(0, Int(ceil($0.timeIntervalSince(ctx.date)))) } ?? seconds
      Button {
        configure.toggle()
      } label: {
        Label(String(format: "%02d:%02d", left / 60, left % 60), systemImage: "timer")
          .monospacedDigit().foregroundStyle(left == 0 ? Color.red : Color.primary)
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
