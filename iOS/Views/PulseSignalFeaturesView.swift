import SwiftUI
import Charts
import HealthCore

struct PulseSignalFeaturesView: View {
    let features: PulseSignalFeatures
    let duration: Double?
    private func ms(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) + " ms" }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent("连续有效间期", value: "\(features.intervalsSeconds.count) 个")
            LabeledContent("中位间期", value: ms(features.medianMilliseconds))
            LabeledContent("最短 / 最长", value: ms(features.minimumMilliseconds) + " / " + ms(features.maximumMilliseconds))
            LabeledContent("段内变异系数", value: features.coefficientOfVariation.formatted(.percent.precision(.fractionLength(1))))
            LabeledContent("连续分析段", value: features.segmentDuration.formatted(.number.precision(.fractionLength(1))) + " 秒")
            if let duration, let coverage = features.coverage(of: duration) {
                LabeledContent("分析段占采集窗口", value: coverage.formatted(.percent.precision(.fractionLength(1))))
            }
            Chart(Array(features.intervalsSeconds.enumerated()), id: \.offset) { index, interval in
                PointMark(x: .value("间期序号", index + 1), y: .value("光学间期", interval * 1000))
                    .foregroundStyle(Color.red)
            }
            .chartYAxisLabel("ms")
            .chartXAxisLabel("有效间期序号")
            .frame(height: 150)
            .accessibilityLabel("连续有效光学间期实际记录散点图")
            Text("仅展示通过门禁的连续分析段；不代表所有搏动，不计算临床 HRV、脉力、浮沉或脏腑诊断。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
