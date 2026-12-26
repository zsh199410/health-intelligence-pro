import SwiftUI
import HealthCore

/// The teaching renderer has no trace/measurement parameter or archive access.
struct PulseTeachingAnimationView: View {
    let name: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playing = false
    private var profile: PulseTeaching.Profile { PulseTeaching.profile(name) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("教学示意 · 非用户波形", systemImage: "graduationcap.fill")
                .font(.headline).foregroundStyle(.teal)
            TimelineView(.animation(minimumInterval: 0.1, paused: reduceMotion || !playing)) { context in
                Canvas { graphics, size in
                    let elapsed = reduceMotion || !playing ? 0 : context.date.timeIntervalSince1970
                    let beat = elapsed * profile.pace
                    let cycle = Int(beat) % 7
                    let pausedBeat = profile.interrupted && (name == "代" ? cycle == 5 : cycle == 2 || cycle == 6)
                    let expansion = pausedBeat ? 0.15 : 0.65 + 0.35 * sin(beat * 2 * .pi)
                    for layer in 0..<3 {
                        let y = 18 + Double(layer) * Double(size.height - 40) / 3
                        let width = Double(size.width) * profile.extent
                        let height = 10 + 22 * profile.width * expansion
                        let rect = CGRect(x: (Double(size.width) - width) / 2, y: y, width: width, height: height)
                        let path = Path(roundedRect: rect, cornerRadius: name == "弦" ? 2 : height / 2)
                        if profile.hollow { graphics.stroke(path, with: .color(.teal.opacity(profile.layers[layer])), lineWidth: 3) }
                        else { graphics.fill(path, with: .color(.teal.opacity(profile.layers[layer]))) }
                    }
                }.frame(height: 150)
            }.accessibilityHidden(true)
            HStack { Text("浮取 / 中取 / 沉取：由上至下").font(.caption); Spacer() }
            Text(profile.teaching).font(.subheadline)
            Text("带宽、亮度、节拍均为解释传统术语的符号，不是压力、脉力或真实采集数值。")
                .font(.caption).foregroundStyle(.secondary)
            if !reduceMotion { Button(playing ? "暂停教学动画" : "播放教学动画") { playing.toggle() } }
            else { Text("已按减少动态效果显示静态示意。").font(.caption).foregroundStyle(.secondary) }
        }.accessibilityElement(children: .contain)
    }
}
