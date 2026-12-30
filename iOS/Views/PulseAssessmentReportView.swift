import SwiftUI
import HealthKit
import HealthCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Read-only observation report, automatically populated from existing
/// HealthKit samples. No new Watch measurement or cloud upload is required.
struct PulseAssessmentReportView: View {
    let input: PulseAssessment
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [String: Row] = [:]
    @State private var rateReferences: [PulseRateReferenceReview.Reference] = []
    @State private var baseline: PulseAssessmentBaseline?
    @State private var measuredComparisons: [PulseMeasuredState.Comparison] = []
    @State private var loading = false
    @State private var refreshFinished = false
    @State private var savedSnapshot: PulseAssessmentSnapshot?
    @State private var saveMessage: String?
    @State private var constitution: ConstitutionStandardScore.Record?
    @State private var constitutionMessage: String?
    @State private var showingConstitution = false
    @State private var showingTraditional = false
    @State private var constitutionLoaded = false
    @State private var evidence: [PulseAssessmentEvidence] = []
    @State private var evidenceMessage: String?
    @State private var traditional: [PulseTraditionalRecord.FourExam] = []
    @State private var traditionalMessage: String?
    @State private var archiveHistory: [PulseArchive.Entry] = []
    @State private var constitutionHistory: [ConstitutionStandardScore.Record] = []
    @State private var palpationHistory: [PulseTraditionalRecord.Palpation] = []
    @State private var evidenceReviewDate = Date()
    @State private var message: String?
    @State private var aiText: String?
    @State private var aiBusy = false
    @State private var aiNote: String?
    @State private var followUpQuestion: PulseInterpretation.Question?
    @State private var followUpText: String?
    @State private var followUpBusy = false
    @State private var followUpNote: String?
    @State private var store = HKHealthStore()
    @State private var resultAppeared = false

    private struct Row {
        let value: String
        let detail: String
        var available = true
        var observation: PulseEvidenceReview.HealthObservation?
    }
    private struct Metric {
        let name: String
        let id: HKQuantityTypeIdentifier
        let unit: HKUnit
        let suffix: String
        var scale: Double = 1
        var hours: Double = 24
        var overlap = false
    }
    private var metrics: [Metric] {
        let bpm = HKUnit.count().unitDivided(by:.minute())
        return [
            .init(name:"心率",id:.heartRate,unit:bpm,suffix:"次/分",overlap:true),
            .init(name:"静息心率",id:.restingHeartRate,unit:bpm,suffix:"次/分",hours:36),
            .init(name:"HRV SDNN",id:.heartRateVariabilitySDNN,unit:.secondUnit(with:.milli),suffix:"毫秒",hours:36,overlap:true),
            .init(name:"呼吸频率",id:.respiratoryRate,unit:bpm,suffix:"次/分",overlap:true),
            .init(name:"血氧",id:.oxygenSaturation,unit:.percent(),suffix:"%",scale:100,overlap:true),
            .init(name:"睡眠腕温",id:.appleSleepingWristTemperature,unit:.degreeCelsius(),suffix:"°C",hours:36),
            .init(name:"体温",id:.bodyTemperature,unit:.degreeCelsius(),suffix:"°C"),
            .init(name:"血糖",id:.bloodGlucose,unit:HKUnit(from:"mg/dL"),suffix:"mmol/L",scale:1/18.01559),
            .init(name:"体重",id:.bodyMass,unit:.gramUnit(with:.kilo),suffix:"kg",hours:168),
            .init(name:"体脂率",id:.bodyFatPercentage,unit:.percent(),suffix:"%",scale:100,hours:168)
        ]
    }
    private let groups: [(String,[String])] = [
        ("心脏与循环",["心率","静息心率","HRV SDNN","ECG 平均心率","血压"]),
        ("呼吸与体温",["呼吸频率","血氧","睡眠腕温","体温"]),
        ("睡眠与活动",["最近睡眠会话","当日步数"]),
        ("代谢与体成分",["血糖","体重","体脂率"])
    ]
    var body: some View {
        NavigationStack {
            PulseScreen {
                PulsePanel("把脉结果", symbol: "heart.fill") {
                    if let tendency {
                        Text(tendency.primary.name + "倾向")
                            .font(.largeTitle.bold())
                            .scaleEffect(resultAppeared ? 1 : 0.92)
                            .opacity(resultAppeared ? 1 : 0)
                            .animation(.spring(response: 0.276, dampingFraction: 0.351),
                                       value: resultAppeared)
                            .accessibilityIdentifier("pulse-constitution-tendency")
                        if let secondary = tendency.secondary {
                            Text("次倾向：" + secondary.name)
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    } else if loading {
                        ProgressView("正在结合手表实测看身体状况…")
                    } else {
                        Text("本次无有效脉率").font(.title2.bold())
                        Text("遮光、两指盖严后重测，成功后立即给出体质倾向。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let rate = input.rate {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(format(rate)).font(.title2.bold()).monospacedDigit()
                            Text("次/分 · " + rhythmText).foregroundStyle(.secondary)
                        }
                    }
                    Text(oneLineState).font(.body)
                    if let tendency {
                        Text(tendency.confidenceText + "依据 " + String(tendency.primary.reasons.count) + " 条。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let watchLine = BodyPanorama.watchComparisonLine(
                        pulseRate: input.rate, watchRate: numericRow("心率"),
                        watchDetail: rows["心率"]?.detail) {
                        Text(watchLine).font(.subheadline)
                            .accessibilityIdentifier("pulse-watch-comparison")
                    }
                    if let historyLine = watchDifferenceHistoryLine {
                        Text(historyLine).font(.subheadline)
                            .accessibilityIdentifier("pulse-watch-difference-history")
                    }
                    if let consistency = PulseReportQuality.consistency(
                        roundRates: input.rounds.map(\.rate)) {
                        ForEach(Array(consistency.textLines.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.subheadline)
                        }
                        .accessibilityIdentifier("pulse-round-consistency")
                    }
                    if let trend = watchTrend {
                        ForEach(Array(trend.textLines.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.subheadline)
                        }
                        .accessibilityIdentifier("pulse-watch-difference-trend")
                    }
                    deepeningSection
                    pulsePhase3Section
                    pulsePhase4Section
                    pulsePhase5Section
                    pulsePhase6Section
                    pulsePhase7Section
                    pulsePhase8Section
                    pulsePhase9Section
                    pulsePhase10Section
                    pulsePhase11Section
                    pulsePhase12Section
                    pulsePhase13Section
                    pulsePhase14Section
                    pulsePhase15Section
                    pulsePhase16Section
                    pulsePhase17Section
                    pulsePhase18Section
                    pulsePhase19Section
                    pulsePhase20Section
                    pulsePhase21Section
                    pulsePhase22Section
                    pulsePhase23Section
                    pulsePhase24Section
                    pulsePhase25Section
                    pulsePhase26Section
                    pulsePhase27Section
                    pulsePhase28Section
                    pulsePhase29Section
                    pulsePhase30Section
                    pulsePhase31Section
                    pulsePhase32Section
                    pulsePhase33Section
                    pulsePhase34Section
                    pulsePhase35Section
                    pulsePhase36Section
                    pulsePhase37Section
                    pulsePhase38Section
                    pulsePhase39Section
                    pulsePhase40Section
                    if let weekLine = sevenDayLine {
                        Text(weekLine).font(.subheadline)
                            .accessibilityIdentifier("pulse-seven-day-tendency")
                    }
                    Text("倾向由本次把脉与手表实测推测，非国标判定、非诊断。依据在下方「详细依据」。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                carePlanPanel
                PulsePanel("追问", symbol: "questionmark.bubble") {
                    followUpSection
                }
                DisclosureGroup("详细依据") {
                    VStack(alignment: .leading, spacing: 20) {
                        detailPart1
                        detailPart2
                    }
                }
            }
            .onAppear {
                withAnimation(.spring(response: 0.390, dampingFraction: 0.744)) {
                    resultAppeared = true
                }
            }
            .navigationTitle("身体状态报告")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { dismiss() } } }
            .sheet(isPresented: $showingConstitution, onDismiss: loadConstitution) {
                NavigationStack {
                    ConstitutionStandardScoreView(onSaved: { record in
                        constitution = ConstitutionStandardScore.verified(record, through: Date())
                        showingConstitution = false
                        if savedSnapshot != nil { saveMessage = "原报告快照不变；新体质结果可通过当前报告分享或 PDF 导出。" }
                    })
                    .toolbar { ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showingConstitution = false }
                    } }
                }
            }
            .sheet(isPresented: $showingTraditional, onDismiss: {
                loadEvidence()
                loadConstitution()
                loadTraditional()
                if savedSnapshot != nil { saveMessage = "已保存的旧报告快照不变；当前补充资料可重新导出。" }
            }) {
                NavigationStack {
                    PulseFourExaminationView(preferredOpticalIDs: evidence.compactMap(\.recordID), onSaved: {
                        showingTraditional = false
                    })
                    .toolbar { ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showingTraditional = false }
                    } }
                }
            }
            .task {
                loadConstitution()
                loadEvidence()
                loadTraditional()
                do { savedSnapshot = try PulseAssessmentSnapshotStore.load().records.first { $0.id == input.id } }
                catch { saveMessage = "历史读取失败，原档案不会被覆盖。" }
                await refresh(authorize:false)
                if let rate = input.rate {
                    WatchStatusReceiver.shared.sendPulse(rate: rate,
                                                         tendency: tendency?.primary.name,
                                                         date: input.date)
                }
            }
        }
    }
    @ViewBuilder private var detailPart1: some View {
                PulsePanel("本次把脉", symbol: "heart.text.square") {
                    Label("本次身体观测",systemImage:"heart.text.square").font(.headline).foregroundStyle(.teal)
                    if let rate = input.rate {
                        Text(format(rate) + " 次/分").font(.largeTitle.weight(.semibold)).monospacedDigit()
                        Text(input.precision ? "三轮实验光学脉率中位数" : "本次实验光学脉率")
                    } else {
                        Text(input.outcome == .inconsistent ? "三轮差异较大" : "本次无有效脉率").font(.title2.bold())
                        if let reason = input.reason { Text(reason).font(.subheadline) }
                    }
                    ForEach(Array(input.rounds.enumerated()),id:\.offset) { i, round in
                        LabeledContent("第 \(i+1) 轮 · " + (round.hand?.rawValue ?? "未标记"),value:format(round.rate) + " 次/分")
                        Text(round.start.formatted() + " – " + round.end.formatted()).font(.caption).foregroundStyle(.secondary)
                        LabeledContent("指尖覆盖 · 峰间距变异", value: round.coverage.formatted(.percent.precision(.fractionLength(1))) + " / " + round.coefficientOfVariation.formatted(.percent.precision(.fractionLength(1))))
                    }
                    if let spread = input.spread { LabeledContent("轮间最大差",value:format(spread) + " 次/分") }
                    Text(input.date.formatted()).font(.caption).foregroundStyle(.secondary)
                    Text("实验初筛通过不代表医学准确性认证，也不代表心律正常。").font(.footnote)
                }
                PulsePanel("把脉体质倾向 · 直接推测", symbol: "leaf") {
                    if let tendency {
                        Text("本次把脉推测：" + tendency.primary.name + "倾向")
                            .font(.title2.bold())
                        if let secondary = tendency.secondary {
                            Text("次倾向：" + secondary.name + "（" + format(secondary.score) + " 分）")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        ForEach(tendency.scores) { item in
                            HStack(spacing: 8) {
                                Text(item.name).frame(width: 52, alignment: .leading)
                                ProgressView(value: item.score, total: 100)
                                Text(format(item.score)).monospacedDigit()
                                    .frame(width: 36, alignment: .trailing)
                            }
                        }
                        if !tendency.primary.reasons.isEmpty {
                            Text("主要依据：" + tendency.primary.reasons.joined(separator: "；"))
                                .font(.subheadline)
                        }
                        Text(tendency.confidenceText).font(.caption).foregroundStyle(.secondary)
                        if let history = tendencyHistory {
                            Text("近 \(history.total) 次把脉常见倾向：\(history.name)（\(history.count)/\(history.total) 次）")
                                .font(.subheadline)
                        }
                        if tendencyShape != nil {
                            Text("本次波形形态已纳入推测（升支、波宽、振幅、一致性）。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text("由本次脉率、节律与手表实测直接推测，不是国标问卷判定，也不是疾病诊断；问卷可作校准，长期多次把脉取常见倾向更可靠。")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else if loading {
                        ProgressView("正在结合手表实测推测体质倾向…")
                    } else {
                        Text("本次无有效脉率，无法推测体质倾向；遮光重测成功后立即给出。")
                            .foregroundStyle(.secondary)
                    }
                }
                PulsePanel("AI 解读 · 端侧", symbol: "sparkles") {
                    ForEach(Array(interpretation.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph).font(.subheadline)
                    }
                    if !interpretation.missingItems.isEmpty {
                        Text("缺失未纳入：" + interpretation.missingItems.joined(separator: "、") + "。缺失不等于正常。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let aiText {
                        Divider()
                        Text("端侧模型改写（只用上方实测事实）").font(.caption).foregroundStyle(.secondary)
                        Text(aiText).font(.subheadline).textSelection(.enabled)
                    }
                    if let aiNote {
                        Text(aiNote).font(.caption).foregroundStyle(.secondary)
                    }
                    Button {
                        Task { await generateAIInterpretation() }
                    } label: {
                        Label(aiBusy ? "端侧模型解读中…" : "用端侧 AI 改写解读", systemImage: "sparkles")
                    }
                    .disabled(aiBusy || loading)
                    .accessibilityIdentifier("pulse-ai-interpretation")
                    Text("解读在本机生成，只解释实测结构化数据，不编造数值、不作诊断；模型不可用时只显示上方规则解读。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                PulsePanel("身体状态摘要 · 本机规则", symbol: "heart.text.square") {
                    ForEach(summary,id:\.self) { Text($0).font(.subheadline) }
                    if loading { ProgressView("读取已有健康记录…") }
                    if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
                    Button("授权或重新读取健康记录") { Task { await refresh(authorize:true) } }.disabled(loading)
                    Text("所有独立读数保留实际时间与来源。时间重叠不代表逐搏同步，不等待手表产生新样本。").font(.footnote)
                }
                PulsePanel("实测身体状态 · 自动分析", symbol: "chart.line.uptrend.xyaxis") {
                    Text("无需问卷。根据实际光学、手表记录和个人历史，分别解释可用证据。")
                        .font(.subheadline)
                        .accessibilityIdentifier("pulse-measured-state-first")
                    if let comparison = PulseHistoryComparison.compare(input, entries: archiveHistory) {
                        LabeledContent("同手同通道历史参照", value: format(comparison.medianRate) + " 次/分")
                        Text("过去 \(comparison.days) 个独立日；本次差值 \(format(comparison.difference)) 次/分。仅比较实际光学数据。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(PulseMeasuredState.Metric.allCases, id: \.rawValue) { metric in
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(metric.rawValue, value: rows[metric.rawValue]?.value ?? (loading ? "读取中" : "—"))
                            if let comparison = measuredComparisons.first(where: { $0.metric == metric }) {
                                ForEach(Array(comparison.textLines.enumerated()), id: \.offset) { index, line in
                                    if index != 0 || !line.isEmpty { Text(line).font(.caption).foregroundStyle(.secondary) }
                                }
                            } else {
                                if let detail = rows[metric.rawValue]?.detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                                Text("尚无可用的同设备近期个人参照；不判断改善、恶化或正常。").font(.caption)
                            }
                        }
                    }
                    Text("血压、血糖、睡眠等其他独立实测记录见下方；没有传感数据时不由脉率倒推。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
    }

    @ViewBuilder private var detailPart2: some View {
                PulsePanel("证据关联解读", symbol: "point.3.connected.trianglepath.dotted") {
                    Text("各来源独立判断：本次实测、问卷、人工观察与专业转录不会互相替代。").font(.subheadline)
                    if findings.isEmpty {
                        Text(input.rounds.isEmpty ? "本次未形成有效光学证据；可继续查看独立健康记录与问卷。" : "正在核对本次档案及来源。")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(findings) { finding in
                        DisclosureGroup(finding.title) {
                            Text(finding.detail).textSelection(.enabled)
                            Text(finding.source.rawValue + " · " + finding.start.formatted() + " – " + finding.end.formatted()).font(.caption)
                            Text(finding.boundary).font(.footnote).foregroundStyle(.secondary)
                            Text("证据ID：" + finding.evidenceIDs.map(\.uuidString).joined(separator: "、")).font(.caption2).textSelection(.enabled)
                        }
                    }
                    Text("历史脉率比较需至少3个独立日、同手同通道及相近时长；不足则不生成差值。传统脏腑理论仅为知识来源，不是本次身体检测结果。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                PulsePanel("手机与手表心率对照", symbol: "applewatch") {
                    if rateMatches.isEmpty {
                        Text(loading ? "正在核对独立参考记录…" : "暂无可匹配的 Apple Watch 心率或 ECG 参考，不生成差值。")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(rateMatches) { match in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("第 \(match.roundIndex + 1) 轮 · \(match.reference.kind.rawValue)").font(.headline)
                            LabeledContent("手机光学", value: format(match.optical.rate) + " 次/分")
                            LabeledContent("手表参考", value: format(match.reference.rate) + " 次/分")
                            LabeledContent("独立数值绝对差", value: format(match.absoluteDifference) + " 次/分")
                            Text(match.relation.rawValue).font(.subheadline)
                            Text("交集 \(format(match.overlapSeconds)) 秒 · 窗口间隔 \(format(match.gapSeconds)) 秒").font(.caption)
                            Text(match.reference.sourceLabel + " · " + match.reference.start.formatted() + " – " + match.reference.end.formatted())
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text("仅从已读取的10分钟内真实参考记录按时间选择；每条参考最多用于一轮。短时光学与较长 ECG 可能并非同一时间窗，数值差不代表测量误差或医学验证。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if input.rounds.count > 1 {
                    PulsePanel("多轮真实波形对照", symbol: "heart.text.square") {
                        PulseWaveformComparisonView(entries: evidence.compactMap { item in
                            guard let id = item.recordID else { return nil }
                            return PulseArchive.Entry(id: id, optical: item.round, waveform: item.waveform, trace: item.trace, signalFeatures: item.features)
                        }, expectedRecordCount: input.rounds.count)
                    }
                }
                PulsePanel("本次脉搏深度分析", symbol: "heart.text.square") {
                    if evidence.isEmpty {
                        Text(input.rounds.isEmpty ? "本次没有有效采集，不显示历史波形或间期。" : "正在读取本次原始档案。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let evidenceMessage { Text(evidenceMessage).font(.caption).foregroundStyle(.secondary) }
                    ForEach(Array(evidence.enumerated()), id: \.offset) { index, item in
                        DisclosureGroup("第 \(index + 1) 轮 · \(item.round.hand?.rawValue ?? "未标记") · \(format(item.round.rate)) 次/分") {
                            DisclosureGroup("质量、单位与算法依据") {
                                ForEach(Array(item.textLines.enumerated()), id: \.offset) { _, line in Text(line).font(.subheadline) }
                            }
                            if let trace = item.trace {
                                PulseStoredTraceView(trace: trace, referenceRate: item.round.rate)
                            }
                            if let features = item.features {
                                PulseSignalFeaturesView(features: features, duration: item.round.end.timeIntervalSince(item.round.start))
                            }
                        }
                    }
                    Text("波形和间期仅来自本次真实采集的有效分析段；不把光学振幅或短时间间期变异当作中医脉力、脉象或临床 HRV。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(groups,id:\.0) { group in
                    PulsePanel(group.0, symbol: "heart.text.square") {
                        ForEach(group.1,id:\.self) { key in
                            VStack(alignment:.leading,spacing:5) {
                                LabeledContent(key,value:rows[key]?.value ?? (loading ? "读取中" : "—"))
                                if let row = rows[key] { Text(row.detail).font(.caption).foregroundStyle(.secondary) }
                                if key == "静息心率", let baseline {
                                    Text("同来源历史 \(baseline.days) 日中位数 \(format(baseline.median))；差值 \(format(baseline.difference)) 次/分。")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                PulsePanel("需要其他资料的身体信息", symbol: "heart.text.square") {
                    Text("肝肾功能、血液成分及器官疾病需要实际化验或医学检查。缺少证据时不作正常或异常判断。")
                    Text("上方体质为把脉倾向推测；国标判定仍走 GB/T 46939-2025 问卷，脏腑辨证须专业资料。")
                    Text("突发胸痛、严重呼吸困难、昏厥或卒中征象应立即寻求急救，不等待把脉。").font(.footnote)
                }
                PulsePanel("可选辅助 · 中医体质问卷", symbol: "leaf") {
                    if let constitution {
                        ConstitutionResultCard(record: constitution)
                        Button("重新辨识体质") { showingConstitution = true }
                    } else {
                        Text(constitutionLoaded ? "尚无有效体质问卷" : "正在读取体质档案…").font(.title3.bold())
                        Text("不用答题也能完成、保存及导出实测报告。若希望获得独立体质问卷结果，可自愿补充。")
                        Button { showingConstitution = true } label: {
                            Label("可选：补充体质问卷", systemImage: "list.clipboard")
                        }.buttonStyle(.bordered)
                        .accessibilityIdentifier("pulse-assessment-constitution-start")
                    }
                    if let constitutionMessage { Text(constitutionMessage).font(.caption).foregroundStyle(.secondary) }
                    Text("依据 GB/T 46939-2025 问卷计分规则，可有多种体质；不属于光学测量结果或疾病诊断。").font(.footnote).foregroundStyle(.secondary)
                }
                PulsePanel("四诊合参 · 明确关联资料", symbol: "list.clipboard") {
                    if traditional.isEmpty { Text("没有与本次光学档案明确关联的四诊资料；不代入其他历史记录。").foregroundStyle(.secondary) }
                    if let traditionalMessage { Text(traditionalMessage).font(.footnote).foregroundStyle(.secondary) }
                    ForEach(traditional) { record in
                        DisclosureGroup(record.observer.rawValue + " · " + record.date.formatted()) {
                            ForEach(PulseTraditionalRecord.Exam.allCases, id: \.self) { exam in
                                LabeledContent(exam.rawValue, value: record.notes[exam] ?? "未记录")
                            }
                            if let conclusion = record.professionalConclusion {
                                Text("专业人员原文转录（未经App核实）：" + conclusion)
                            }
                        }
                    }
                    Button("补充本次四诊资料") { showingTraditional = true }
                        .accessibilityIdentifier("pulse-assessment-add-four-exam")
                }
                PulsePanel("报告与专业资料", symbol: "heart.text.square") {
                    Button { saveSnapshot() } label: {
                        Label(savedSnapshot == nil ? "保存本次报告" : "已保存本次报告", systemImage: "tray.and.arrow.down")
                    }.disabled(loading || !refreshFinished || !constitutionLoaded || savedSnapshot != nil)
                    .accessibilityIdentifier("pulse-assessment-save")
                    if let savedSnapshot {
                        NavigationLink("查看已保存快照") { PulseAssessmentSnapshotView(snapshot: savedSnapshot) }
                    }
                    if let saveMessage { Text(saveMessage).font(.caption).foregroundStyle(.secondary) }
                    Text("保存独立本地副本，可在报告历史中删除。").font(.footnote)
                    ShareLink(item:reportText) { Label("分享本次报告",systemImage:"square.and.arrow.up") }.disabled(loading || !refreshFinished)
                    if refreshFinished && !loading { PulseAssessmentPDFControls(text: reportText, rounds: input.rounds, traces: evidence.map(\.trace), constitution: constitution, tendency: tendency).id(reportText) }
                    Button("中医体质重新辨识") { showingConstitution = true }
                    Button("四诊专业记录") { showingTraditional = true }
                    NavigationLink("实际健康记录与趋势") { PulseAdditionalHealthView() }
                }
    }

    @ViewBuilder private var followUpSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(PulseInterpretation.Question.allCases, id: \.rawValue) { question in
                Button(question.rawValue) {
                    followUpQuestion = question
                    followUpText = nil
                    followUpNote = nil
                }
                .buttonStyle(.bordered)
                .tint(followUpQuestion == question ? .accentColor : .secondary)
                .animation(HealthTheme.settleSpring, value: followUpQuestion)
                .accessibilityIdentifier("pulse-followup-" + question.rawValue)
            }
        }
        if let question = followUpQuestion {
            followUpAnswer(question)
        }
    }

    @ViewBuilder private func followUpAnswer(
        _ question: PulseInterpretation.Question) -> some View {
        let answer = followUpResult(question)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(answer.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                Text(paragraph).font(.subheadline)
            }
            if !answer.missingItems.isEmpty {
                Text("缺失未纳入：" + answer.missingItems.joined(separator: "、") + "。缺失不等于正常。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let followUpText {
                Divider()
                Text("端侧模型改写（只用上方实测事实）").font(.caption).foregroundStyle(.secondary)
                Text(followUpText).font(.subheadline).textSelection(.enabled)
            }
            if let followUpNote {
                Text(followUpNote).font(.caption).foregroundStyle(.secondary)
            }
            Button {
                Task { await generateFollowUpAI(question) }
            } label: {
                Label(followUpBusy ? "端侧模型解读中…" : "用端侧 AI 改写这条追问",
                      systemImage: "sparkles")
            }
            .disabled(followUpBusy || loading)
            .accessibilityIdentifier("pulse-followup-ai")
        }
        .accessibilityIdentifier("pulse-followup-answer")
    }

    private func followUpResult(
        _ question: PulseInterpretation.Question) -> PulseInterpretation.Result {
        let priorities = carePlan.careSections.compactMap { section in
            section.items.first.map { section.title + "：" + $0 }
        }
        return PulseInterpretation.followUp(
            question, inputs: interpretationInputs,
            previous: previousPulse,
            carePriorities: priorities,
            redFlags: carePlan.redFlagItems)
    }

    /// 上一次把脉档案（早于本次开始的最近一条），倾向用档案脉率/节律现算，
    /// 口径与近7天行一致，不含手表校准。
    private var previousPulse: PulseInterpretation.Previous? {
        let start = input.rounds.map(\.start).min() ?? input.date
        guard let entry = archiveHistory
            .filter({ $0.optical.end < start })
            .max(by: { $0.optical.end < $1.optical.end }) else { return nil }
        let primary = PulseConstitutionTendency.evaluate(.init(
            rate: entry.optical.rate,
            intervalCV: entry.optical.coefficientOfVariation))?.primary.name
        return .init(rate: entry.optical.rate, tendencyPrimary: primary,
                     dateText: entry.optical.end.formatted(
                        .dateTime.month().day().locale(Locale(identifier: "zh_CN"))))
    }

    @MainActor private func generateFollowUpAI(
        _ question: PulseInterpretation.Question) async {
        guard !followUpBusy else { return }
        followUpBusy = true
        followUpNote = nil
        defer { followUpBusy = false }
        let answer = followUpResult(question)
        let outcome = await foundationRewrite(facts: answer.factLines,
                                              missing: answer.missingItems)
        followUpText = outcome.text
        followUpNote = outcome.note
    }

    private var carePlan: PulseCarePlan.Result {
        let cv = input.rounds.isEmpty ? nil
            : input.rounds.map(\.coefficientOfVariation).sorted()[input.rounds.count / 2]
        return PulseCarePlan.generate(.init(
            primaryTendency: tendency?.primary.name,
            secondaryTendency: tendency?.secondary?.name,
            confidenceText: tendency?.confidenceText,
            reasonCount: tendency?.primary.reasons.count ?? 0,
            questionnaireDone: questionnairePrimary != nil,
            historyCount: archiveHistory.count,
            rate: input.rate, intervalCV: cv,
            restingHeartRate: numericRow("静息心率"),
            hrvSDNN: numericRow("HRV SDNN"),
            respiratoryRate: numericRow("呼吸频率"),
            oxygenSaturation: numericRow("血氧"),
            sleepHours: numericRow("最近睡眠会话").map { $0 / 60 },
            steps: numericRow("当日步数"),
            coverage: medianCoverage,
            roundSpread: input.spread,
            roundCount: input.rounds.count))
    }

    @ViewBuilder private var carePlanPanel: some View {
        PulsePanel("详细结果与保养方案", symbol: "leaf.fill") {
            if let hint = BodyPanorama.priorityRetestHint(
                confidenceText: tendency?.confidenceText,
                hasWatchData: numericRow("静息心率") != nil || numericRow("HRV SDNN") != nil,
                questionnaireDone: questionnairePrimary != nil,
                historyCount: archiveHistory.count) {
                Label(hint, systemImage: "exclamationmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("pulse-priority-retest")
            }
            ForEach(Array(carePlan.qualityLines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.subheadline.weight(.semibold))
            }
            .accessibilityIdentifier("pulse-care-quality-tier")
            Text(PulseReportQuality.retestReminder(
                tier: qualityTier, historyCount: archiveHistory.count,
                daysSincePrevious: daysSincePrevious))
                .font(.subheadline)
                .accessibilityIdentifier("pulse-retest-reminder")
            carePlanCare
            DisclosureGroup("身体状态逐项说明") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(carePlan.stateItems.enumerated()), id: \.offset) { _, item in
                        Text("· " + item).font(.subheadline)
                    }
                }
            }
            carePlanRetest
        }
        .accessibilityIdentifier("pulse-care-plan")
    }

    @ViewBuilder private var carePlanCare: some View {
        ForEach(carePlan.careSections) { section in
            VStack(alignment: .leading, spacing: 4) {
                Text(section.title).font(.headline)
                ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
                    Text("· " + item).font(.subheadline)
                }
            }
        }
    }

    @ViewBuilder private var carePlanRetest: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("复测建议").font(.headline)
            ForEach(Array(carePlan.retestItems.enumerated()), id: \.offset) { _, item in
                Text("· " + item).font(.subheadline)
            }
            if !carePlan.accuracyItems.isEmpty {
                Text("让结果更准").font(.headline)
                ForEach(Array(carePlan.accuracyItems.enumerated()), id: \.offset) { _, item in
                    Text("· " + item).font(.subheadline)
                }
            }
            Text("就医提醒").font(.headline).foregroundStyle(.red)
            ForEach(Array(carePlan.redFlagItems.enumerated()), id: \.offset) { _, item in
                Text("· " + item).font(.subheadline)
            }
            Text("保养方案为养生参考，非诊断非治疗，不含用药建议。")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var rhythmText: String {
        guard !input.rounds.isEmpty else { return "节律待测" }
        let cv = input.rounds.map(\.coefficientOfVariation).sorted()[input.rounds.count / 2]
        if cv <= 0.05 { return "节律规整" }
        if cv <= 0.09 { return "节律基本规整" }
        return "节律波动较大，建议复测"
    }

    private var oneLineState: String {
        if let first = interpretation.paragraphs.first, !first.isEmpty {
            return first
        }
        return "本次实测已记录，详细身体状态见下方依据。"
    }

    private func numericRow(_ key: String) -> Double? {
        guard let value = rows[key]?.value, rows[key]?.available == true,
              let first = value.split(separator: " ").first else { return nil }
        return Double(first)
    }
    private var tendencyShape: PulseWaveformMorphology.Summary? {
        for item in evidence {
            guard let trace = item.trace else { continue }
            if case .available(let summary) = PulseWaveformMorphology.analyze(trace, referenceRate: item.round.rate) {
                return summary
            }
        }
        return nil
    }
    private var questionnairePrimary: String? {
        constitution?.results
            .filter { $0.outcome != .no }
            .max(by: { $0.score < $1.score })?.table.label
    }
    private var sevenDayLine: String? {
        let history: [(date: Date, primary: String)] = archiveHistory.compactMap { entry in
            guard let result = PulseConstitutionTendency.evaluate(.init(
                rate: entry.optical.rate,
                intervalCV: entry.optical.coefficientOfVariation)) else { return nil }
            return (date: entry.optical.end, primary: result.primary.name)
        }
        return BodyPanorama.sevenDayTendencyLine(
            history: history, currentPrimary: tendency?.primary.name, now: Date())
    }
    private var tendencyHistory: (name: String, count: Int, total: Int)? {
        let recent = archiveHistory.sorted { $0.optical.end > $1.optical.end }.prefix(10).map {
            (rate: $0.optical.rate, intervalCV: $0.optical.coefficientOfVariation)
        }
        return PulseConstitutionTendency.historySummary(Array(recent))
    }
    private var tendency: PulseConstitutionTendency.Result? {
        guard let rate = input.rate, !input.rounds.isEmpty else { return nil }
        let cv = input.rounds.map(\.coefficientOfVariation).sorted()[input.rounds.count / 2]
        let shape = tendencyShape
        return PulseConstitutionTendency.evaluate(.init(
            rate: rate, intervalCV: cv,
            restingHeartRate: numericRow("静息心率"),
            hrvSDNN: numericRow("HRV SDNN"),
            respiratoryRate: numericRow("呼吸频率"),
            oxygenSaturation: numericRow("血氧"),
            wristTemperature: numericRow("睡眠腕温"),
            bodyTemperature: numericRow("体温"),
            sleepHours: numericRow("最近睡眠会话").map { $0 / 60 },
            bodyFatPercentage: numericRow("体脂率"),
            steps: numericRow("当日步数"),
            relativeAmplitude: shape?.median(\.relativeAmplitude),
            riseSeconds: shape?.median(\.riseSeconds),
            widthSeconds: shape?.median(\.halfHeightWidthSeconds),
            adjacentSimilarity: shape?.adjacentSimilarity,
            questionnairePrimary: questionnairePrimary))
    }
    private var interpretationInputs: PulseInterpretation.Inputs {
        let shape = tendencyShape
        let cv = input.rounds.isEmpty ? nil
            : input.rounds.map(\.coefficientOfVariation).sorted()[input.rounds.count / 2]
        return .init(
            rate: input.rate, intervalCV: cv,
            relativeAmplitude: shape?.median(\.relativeAmplitude),
            riseSeconds: shape?.median(\.riseSeconds),
            widthSeconds: shape?.median(\.halfHeightWidthSeconds),
            adjacentSimilarity: shape?.adjacentSimilarity,
            tendencyPrimary: tendency?.primary.name,
            tendencySecondary: tendency?.secondary?.name,
            tendencyScore: tendency?.primary.score,
            tendencyReasons: tendency?.primary.reasons ?? [],
            tendencyConfidence: tendency?.confidenceText,
            restingHeartRate: numericRow("静息心率"),
            hrvSDNN: numericRow("HRV SDNN"),
            respiratoryRate: numericRow("呼吸频率"),
            oxygenSaturation: numericRow("血氧"),
            sleepHours: numericRow("最近睡眠会话").map { $0 / 60 },
            baselineDifference: baseline?.difference,
            baselineDays: baseline?.days)
    }
    private var interpretation: PulseInterpretation.Result {
        PulseInterpretation.generate(interpretationInputs)
    }
    @MainActor private func generateAIInterpretation() async {
        guard !aiBusy else { return }
        aiBusy = true
        aiNote = nil
        defer { aiBusy = false }
        let outcome = await foundationRewrite(facts: interpretation.factLines,
                                              missing: interpretation.missingItems)
        if let text = outcome.text { aiText = text }
        aiNote = outcome.note
    }

    /// 端侧改写唯一通道：只用事实行，禁新增数值/诊断。
    /// 不可用/失败时返回 note，调用方只显示规则版并明示。
    @MainActor private func foundationRewrite(
        facts: [String], missing: [String]) async -> (text: String?, note: String?) {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return await runFoundationModel(facts: facts, missing: missing)
        }
        return (nil, "当前系统不支持端侧模型，已只显示规则解读。")
        #else
        return (nil, "当前构建不支持端侧模型，已只显示规则解读。")
        #endif
    }
    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    @MainActor private func runFoundationModel(
        facts: [String], missing: [String]) async -> (text: String?, note: String?) {
        let model = SystemLanguageModel.default
        guard model.availability == .available else {
            return (nil, "端侧模型当前不可用（未下载或设备不支持），已只显示规则解读。")
        }
        let instructions = "你是健康报告解读助手。只能使用用户给出的实测事实改写成通顺的中文段落；禁止新增任何数值、禁止疾病诊断、禁止中医辨证结论、禁止推测缺失数据。缺失项只能说明未纳入。保留不确定性，不使用正常或异常断言。"
        let prompt = "实测事实（每行一条）：\n" + facts.joined(separator: "\n")
            + "\n缺失未纳入：" + missing.joined(separator: "、")
            + "\n请改写成两到三段自然中文解读。"
        do {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt)
            let content = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if content.isEmpty {
                return (nil, "端侧模型未返回内容，已只显示规则解读。")
            }
            return (content, nil)
        } catch {
            return (nil, "端侧模型解读失败，已只显示规则解读。")
        }
    }
    #endif
    private var rateMatches: [PulseRateReferenceReview.Match] {
        PulseRateReferenceReview.matches(input, references: rateReferences)
    }
    private var findings: [PulseEvidenceReview.Finding] {
        PulseEvidenceReview.findings(assessment: input, evidence: evidence, history: archiveHistory,
            constitution: constitution, constitutionHistory: constitutionHistory,
            health: rows.values.compactMap(\.observation).sorted { $0.name < $1.name }, fourExam: traditional,
            palpations: palpationHistory, through: evidenceReviewDate)
    }
    private var summary: [String] {
        var lines = [input.rate != nil ? "本次已获得实验光学脉率。" : "本次无有效合并脉率；历史健康记录不替代本次结果。"]
        if let baseline {
            lines.append("最近静息心率与同来源历史日中位数相差 \(format(baseline.difference)) 次/分；原因不能由这一差值确定。")
        } else { lines.append("静息心率同来源基线不足或尚未读取，暂不比较。") }
        if let sleep = rows["最近睡眠会话"], sleep.available { lines.append("最近睡眠记录 \(sleep.value)，不能仅据时长判断恢复程度。") }
        if !loading {
            let count = groups.flatMap { $0.1 }.filter { rows[$0]?.available != true }.count
            if count > 0 { lines.append("\(count) 项尚无可用读数；缺失不等于正常。") }
        }
        if input.outcome == .rejected || input.outcome == .stopped { lines.append("下一步：调整覆盖与遮光、休息后重测；本次不使用历史值生成脉率。") }
        if input.outcome == .inconsistent { lines.append("下一步：保持同手、同姿势和环境，在充分休息后重新完成三轮。") }
        if let tendency { lines.append("把脉推测体质倾向：" + tendency.primary.name + "（倾向推测，非国标判定）。") }
        lines.append("睡眠、活动、疲劳和测量环境都可能影响指标，持续变化需结合实际情况评估。")
        return lines
    }
    private var reportText: String {
        var lines = ["身体状态报告 · \(input.date.formatted())", "实测身体状态 · 自动分析"] + summary
        for comparison in measuredComparisons { lines += comparison.textLines }
        if measuredComparisons.isEmpty { lines.append("尚无符合条件的近期同设备个人参照；保留独立实测读数。") }
        if let rate = input.rate { lines.append("本次实验光学脉率：\(format(rate)) 次/分") }
        if let reason = input.reason { lines.append(reason) }
        for (i, round) in input.rounds.enumerated() {
            lines.append("第 \(i+1) 轮：\(format(round.rate)) 次/分；\(round.hand?.rawValue ?? "未标记")；\(round.start.formatted()) – \(round.end.formatted())；覆盖 \(round.coverage.formatted(.percent.precision(.fractionLength(1))))")
        }
        if let spread = input.spread { lines.append("轮间最大差：\(format(spread)) 次/分") }
        if let tendency { lines += tendency.textLines }
        lines += interpretation.textLines
        if let consistency = PulseReportQuality.consistency(roundRates: input.rounds.map(\.rate)) {
            lines += consistency.textLines
        }
        if let trend = watchTrend { lines += trend.textLines }
        lines += deepeningLines
        lines.append(PulseReportQuality.retestReminder(
            tier: qualityTier, historyCount: archiveHistory.count,
            daysSincePrevious: daysSincePrevious))
        lines += carePlan.textLines
        lines.append("手机与手表心率对照 · 独立数值")
        if rateMatches.isEmpty { lines.append("无可匹配的 Apple Watch 心率或 ECG 参考。") }
        for match in rateMatches { lines += match.textLines }
        lines += ["证据关联解读"] + PulseEvidenceReview.textLines(findings)
        if let traditionalMessage { lines.append(traditionalMessage) }
        lines.append("本次脉搏深度分析")
        if evidence.isEmpty { lines.append("无可用本次波形或间期明细。") }
        if let evidenceMessage { lines.append(evidenceMessage) }
        for (index, item) in evidence.enumerated() {
            lines.append("第 \(index + 1) 轮")
            lines += item.textLines
        }
        if input.rounds.count > 1 {
            let entries = evidence.compactMap { item -> PulseArchive.Entry? in
                guard let id = item.recordID else { return nil }
                return PulseArchive.Entry(id: id, optical: item.round, waveform: item.waveform, trace: item.trace, signalFeatures: item.features)
            }
            if entries.count == input.rounds.count { lines += PulseWaveformRepeatability.textLines(PulseWaveformRepeatability.analyze(entries)) }
            else { lines.append("跨轮形态比较不可用：本次原始档案缺失，不挑选成功轮次。") }
        }
        lines.append("上述为光学有效分析段，不等同于临床 HRV 或传统脉象。")
        for (_,keys) in groups {
            for key in keys { lines.append("\(key)：\(rows[key]?.value ?? "—") · \(rows[key]?.detail ?? "尚无记录")") }
        }
        lines.append("可选辅助 · 中医体质问卷（不影响报告）")
        if let constitution {
            lines.append("GB/T 46939-2025 计分 · 问卷日期 \(constitution.date.formatted())")
            lines.append(constitution.date > input.date ? "报告观测后补充问卷，非同期测量。" : "历史问卷，非本次光学测量。")
            for item in constitution.results {
                lines.append("\(item.table.label)：\(format(item.score)) 分 · \(item.outcome.rawValue)")
            }
        } else { lines.append("尚无有效体质问卷；上方把脉倾向为实测推测，问卷可作校准。") }
        if let constitution {
            lines.append("体质特点与日常观察建议（一般健康教育）")
            lines.append("一般生活方式参考：WHO 身体活动与久坐指南 https://www.who.int/publications/i/item/9789240015128 ；中国营养学会膳食指南 https://dg.cnsoc.org/ 。不等于体质特异性治疗证据。")
            for item in ConstitutionGuidance.confirmed(constitution) + ConstitutionGuidance.tendencies(constitution) {
                let detail = ConstitutionGuidance.content(item.table)
                lines += [item.table.label + " · " + item.outcome.rawValue, detail.characteristics, detail.daily, detail.observe]
            }
        }
        lines.append("四诊合参 · 明确关联资料")
        if traditional.isEmpty { lines.append(traditionalMessage ?? "没有本次明确关联的四诊资料。") }
        for record in traditional {
            lines.append(record.id.uuidString + " · " + record.observer.rawValue + " · " + record.date.formatted())
            for exam in PulseTraditionalRecord.Exam.allCases { lines.append(exam.rawValue + "：" + (record.notes[exam] ?? "未记录")) }
            if let conclusion = record.professionalConclusion { lines.append("专业人员原文转录，未经App核实：" + conclusion) }
        }
        lines.append("时段交集非逐搏同步；无数据不代表正常。未评估器官功能，不作疾病或中医辨证诊断。")
        return lines.joined(separator:"\n")
    }
    @MainActor private func loadEvidence() {
        do {
            archiveHistory = try PulseLocalArchive.load().entries
            evidence = PulseAssessmentEvidence.match(input, entries: archiveHistory)
            evidenceMessage = nil
        } catch {
            archiveHistory = []
            evidence = PulseAssessmentEvidence.match(input, entries: [])
            evidenceMessage = "原始档案读取失败，不替换为历史记录。"
        }
    }
    @MainActor private func loadTraditional() {
        let ids = Set(evidence.compactMap(\.recordID))
        let now = Date()
        evidenceReviewDate = now
        do { palpationHistory = try PulseTraditionalStore.read("palpation-v1.json", as: PulseTraditionalRecord.Palpation.self) }
        catch { palpationHistory = [] }
        do {
            let all = try PulseTraditionalStore.read("four-exam-v1.json", as: PulseTraditionalRecord.FourExam.self)
            let counts = Dictionary(grouping: all, by: \.id)
            let linked = all.filter { $0.opticalRecordID.map(ids.contains) == true }
            let valid = linked.filter { item in
                guard counts[item.id]?.count == 1, item.date.timeIntervalSince1970.isFinite, item.date <= now,
                      let rebuilt = PulseTraditionalRecord.FourExam(id: item.id, date: item.date, observer: item.observer, notes: item.notes, opticalRecordID: item.opticalRecordID, palpationRecordID: item.palpationRecordID, constitutionRecordID: item.constitutionRecordID, professionalConclusion: item.professionalConclusion) else { return false }
                return rebuilt == item
            }.sorted { $0.date > $1.date }
            traditional = Array(valid.prefix(5))
            var notices: [String] = []
            if valid.count != linked.count { notices.append("部分关联资料重复或校验失败，未纳入本报告。") }
            if valid.count > 5 { notices.append("本报告仅呈现最近5份有效关联资料；完整资料保留在四诊记录中。") }
            traditionalMessage = notices.isEmpty ? nil : notices.joined(separator: "\n")
        } catch { traditional = []; traditionalMessage = "本地四诊资料读取失败，原文件未覆盖。" }
    }
    @MainActor private func loadConstitution() {
        do {
            let records = try PulseConstitutionScoreStore.read()
            constitutionHistory = records
            evidenceReviewDate = Date()
            constitution = ConstitutionStandardScore.latestVerified(records, through: Date())
            constitutionMessage = records.isEmpty || constitution != nil ? nil : "历史问卷未通过版本或计分核验，请重新辨识。"
        } catch {
            constitution = nil; constitutionMessage = "体质档案读取失败，原文件未覆盖。"
        }
        constitutionLoaded = true
    }
    @MainActor private func saveSnapshot() {
        guard !loading, refreshFinished, savedSnapshot == nil else { return }
        guard let value = PulseAssessmentSnapshot(assessment: input, savedAt: Date(), text: reportText, traces: evidence.count == input.rounds.count ? evidence.map(\.trace) : nil, constitution: constitution, tendencyPrimary: tendency?.primary.name, tendencyScore: tendency?.primary.score) else {
            saveMessage = "报告内容过长或来源校验未完成，未保存不完整副本；原档案不变。"
            return
        }
        do { try PulseAssessmentSnapshotStore.save(value); savedSnapshot = value; saveMessage = "本次报告已保存至本地历史。" }
        catch { saveMessage = "报告保存失败，原档案未覆盖。" }
    }
    private func format(_ x: Double) -> String { x.formatted(.number.precision(.fractionLength(0...2))) }
    private func label(_ s: HKSample) -> String {
        let parts = [s.sourceRevision.source.name,s.device?.name,s.device?.hardwareVersion].compactMap { $0 }
        return parts.joined(separator:" · ") + (s.metadata?[HKMetadataKeyWasUserEntered] as? Bool == true ? " · 手动录入" : "")
    }
    private func row(_ value: String, start: Date, end: Date, source: String, hours: Double, overlap: Bool = false, sample: HKSample? = nil, name: String = "") -> Row? {
        let relation = input.relation(start:start,end:end,recentHours:hours,allowOverlap:overlap)
        guard relation != .invalid else { return nil }
        let observation = sample.map { item in
            let sourceClass = PulseEvidenceReview.healthSource(deviceModel: item.device?.model, manufacturer: item.device?.manufacturer,
                manuallyEntered: item.metadata?[HKMetadataKeyWasUserEntered] as? Bool == true)
            return PulseEvidenceReview.HealthObservation(id: item.uuid, name: name, value: value,
                source: sourceClass, sourceLabel: source, start: start, end: end)
        }
        return Row(value:value,detail:relation.rawValue + " · " + source + " · " + start.formatted() + " – " + end.formatted(), observation: observation)
    }
    @MainActor private func refresh(authorize: Bool) async {
        guard !loading else { return }
        guard HKHealthStore.isHealthDataAvailable() else { message = "当前设备不支持健康数据。"; refreshFinished = true; return }
        loading = true; refreshFinished = false
        defer { loading = false; refreshFinished = !Task.isCancelled }
        let descriptors = metrics
        if authorize {
            var types = Set<HKObjectType>()
            for m in descriptors { if let type = HKObjectType.quantityType(forIdentifier:m.id) { types.insert(type) } }
            for id in [HKQuantityTypeIdentifier.bloodPressureSystolic,.bloodPressureDiastolic,.stepCount] {
                if let type = HKObjectType.quantityType(forIdentifier:id) { types.insert(type) }
            }
            if let sleep = HKObjectType.categoryType(forIdentifier:.sleepAnalysis) { types.insert(sleep) }
            types.insert(HKObjectType.electrocardiogramType())
            do { try await store.requestAuthorization(toShare:[],read:types) }
            catch { message = "健康访问请求未完成，仍可查看本次光学记录。"; return }
        }
        let cutoff = input.date.addingTimeInterval(-31*86400)
        let predicate = HKQuery.predicateForSamples(withStart:cutoff,end:input.date,options:[.strictStartDate,.strictEndDate])
        var next: [String: Row] = [:]
        var references: [PulseRateReferenceReview.Reference] = []
        var newBaseline: PulseAssessmentBaseline?
        var comparisons: [PulseMeasuredState.Comparison] = []
        let failed = Row(value:"—",detail:"读取失败",available:false)
        let missing = Row(value:"—",detail:"暂无可读取记录",available:false)
        for m in descriptors {
            guard !Task.isCancelled else { return }
            guard let type = HKObjectType.quantityType(forIdentifier:m.id) else { continue }
            do {
                let measuredMetric = PulseMeasuredState.Metric(rawValue: m.name)
                let samples = try await query(type,predicate:predicate,limit:m.id == .restingHeartRate ? 201 : 1)
                    .compactMap { $0 as? HKQuantitySample }
                var chosen = samples.first
                if m.overlap && !input.rounds.isEmpty {
                    var overlapping: [HKQuantitySample] = []
                    for round in input.rounds {
                        let window = NSCompoundPredicate(andPredicateWithSubpredicates: [
                            predicate, HKQuery.predicateForSamples(withStart: round.start, end: round.end)
                        ])
                        let matches = try await query(type, predicate: window, limit: 10).compactMap { $0 as? HKQuantitySample }
                        overlapping += matches.filter { sample in
                            let value = sample.quantity.doubleValue(for: m.unit) * m.scale
                            return value.isFinite && value > 0 && (m.suffix != "%" || value <= 100) &&
                                input.relation(start: sample.startDate, end: sample.endDate, recentHours: m.hours) == .overlap
                        }
                    }
                    if let best = overlapping.max(by: { $0.endDate < $1.endDate }) { chosen = best }
                }
                guard let s = chosen else { continue }
                let value = s.quantity.doubleValue(for:m.unit)*m.scale
                guard value.isFinite, value > 0, m.suffix != "%" || value <= 100 else { continue }
                next[m.name] = row(format(value)+" "+m.suffix,start:s.startDate,end:s.endDate,source:label(s),hours:m.hours,overlap:m.overlap,sample:s,name:m.name)
                if let measuredMetric, input.date.timeIntervalSince(s.endDate) <= measuredMetric.recentHours * 3600,
                   let device = s.device?.localIdentifier, !device.isEmpty,
                   PulseEvidenceReview.healthSource(deviceModel: s.device?.model, manufacturer: s.device?.manufacturer,
                       manuallyEntered: s.metadata?[HKMetadataKeyWasUserEntered] as? Bool == true) == .watch {
                    // Read bounded history separately. Reaching the cap means
                    // incomplete coverage: omit comparison, retain actual row.
                    do {
                        let historical = try await query(type, predicate: predicate, limit: 1001).compactMap { $0 as? HKQuantitySample }
                        if historical.count <= 1000 {
                            let points = historical.filter {
                                $0.device?.localIdentifier == device &&
                                $0.sourceRevision.source.bundleIdentifier == s.sourceRevision.source.bundleIdentifier &&
                                $0.sourceRevision.version == s.sourceRevision.version &&
                                PulseEvidenceReview.healthSource(deviceModel: $0.device?.model, manufacturer: $0.device?.manufacturer,
                                    manuallyEntered: $0.metadata?[HKMetadataKeyWasUserEntered] as? Bool == true) == .watch
                            }.map { p in PulseHealthTrend.Point(id: p.uuid, start: p.startDate, end: p.endDate,
                                value: p.quantity.doubleValue(for: m.unit)*m.scale, source: label(p)) }
                            let current = PulseHealthTrend.Point(id: s.uuid, start: s.startDate, end: s.endDate, value: value, source: label(s))
                            if let result = PulseMeasuredState.compare(metric: measuredMetric, current: current, prior: points, through: input.date) {
                                comparisons.append(result)
                            }
                        }
                    } catch { /* Baseline unavailable, actual row remains. */ }
                }
                if m.id == .restingHeartRate, samples.count <= 200,
                   input.date.timeIntervalSince(s.endDate) <= m.hours*3600,
                   let device = s.device?.localIdentifier, !device.isEmpty,
                   s.metadata?[HKMetadataKeyWasUserEntered] as? Bool != true {
                    let points = samples.filter {
                        $0.device?.localIdentifier == device &&
                        $0.sourceRevision.source.bundleIdentifier == s.sourceRevision.source.bundleIdentifier &&
                        $0.sourceRevision.version == s.sourceRevision.version &&
                        $0.metadata?[HKMetadataKeyWasUserEntered] as? Bool != true
                    }.map { p in PulseHealthTrend.Point(id:p.uuid,start:p.startDate,end:p.endDate,
                        value:p.quantity.doubleValue(for:m.unit)*m.scale,source:label(p)) }
                    let current = PulseHealthTrend.Point(id:s.uuid,start:s.startDate,end:s.endDate,value:value,source:label(s))
                    newBaseline = PulseAssessmentBaseline(current:current,prior:points)
                }
            } catch { next[m.name] = failed }
        }
        if let type = HKObjectType.correlationType(forIdentifier:.bloodPressure),
           let sys = HKObjectType.quantityType(forIdentifier:.bloodPressureSystolic),
           let dia = HKObjectType.quantityType(forIdentifier:.bloodPressureDiastolic) {
            do {
                if let c = try await query(type,predicate:predicate,limit:1).first as? HKCorrelation,
                   c.objects(for:sys).count == 1,c.objects(for:dia).count == 1,
                   let s = c.objects(for:sys).first as? HKQuantitySample,
                   let d = c.objects(for:dia).first as? HKQuantitySample {
                    let a = s.quantity.doubleValue(for:.millimeterOfMercury()), b = d.quantity.doubleValue(for:.millimeterOfMercury())
                    if a.isFinite,b.isFinite,a>0,b>0 {
                        next["血压"] = row(format(a)+"/"+format(b)+" mmHg",start:c.startDate,end:c.endDate,source:label(c)+" · 同一血压记录",hours:24,sample:c,name:"血压")
                    }
                }
            } catch { next["血压"] = failed }
        }
        do {
            let samples = try await query(HKObjectType.electrocardiogramType(),predicate:predicate,limit:1)
            if let e = samples.first as? HKElectrocardiogram, let q = e.averageHeartRate {
                let rate = q.doubleValue(for:HKUnit.count().unitDivided(by:.minute()))
                if rate.isFinite,rate>0 { next["ECG 平均心率"] = row(format(rate)+" 次/分",start:e.startDate,end:e.endDate,source:label(e),hours:24,overlap:true,sample:e,name:"ECG 平均心率") }
            }
        } catch { next["ECG 平均心率"] = failed }
        do {
            let intervals = try await HealthKitRepository().sleepIntervals(through:input.date)
            if let mainSleep = SleepSession.mainSleep(from:intervals) {
                let minutes = mainSleep.main.asleepMinutes
                if minutes>0 {
                    var source = "HealthKit · 最近一夜主睡眠"
                    if let nap = mainSleep.nap { source += "；午睡 \(nap.asleepMinutes) 分钟单独计" }
                    next["最近睡眠会话"] = row("\(minutes) 分钟",start:mainSleep.main.window.lowerBound,end:mainSleep.main.window.upperBound,source:source,hours:36)
                }
            }
        } catch { next["最近睡眠会话"] = failed }
        if let type = HKObjectType.quantityType(forIdentifier:.stepCount) {
            let start = Calendar.current.startOfDay(for:input.date)
            let p = HKQuery.predicateForSamples(withStart:start,end:input.date,options:[.strictStartDate,.strictEndDate])
            do {
                let steps: Double? = try await withCheckedThrowingContinuation { continuation in
                    store.execute(HKStatisticsQuery(quantityType:type,quantitySamplePredicate:p,options:.cumulativeSum) { _,result,error in
                        if let error { continuation.resume(throwing:error) }
                        else { continuation.resume(returning:result?.sumQuantity()?.doubleValue(for:.count())) }
                    })
                }
                if let steps, steps.isFinite,steps>=0 {
                    next["当日步数"] = row(format(steps)+" 步",start:start,end:input.date,source:"HealthKit · 截止报告时间日累计",hours:36)
                }
            } catch { next["当日步数"] = failed }
        }
        if let first = input.rounds.first, !Task.isCancelled {
            let lower = first.start.addingTimeInterval(-600)
            let referencePredicate = HKQuery.predicateForSamples(withStart: lower, end: input.date, options: [.strictEndDate])
            if let type = HKObjectType.quantityType(forIdentifier: .heartRate) {
                do {
                    let samples = try await query(type, predicate: referencePredicate, limit: 200)
                    for case let sample as HKQuantitySample in samples {
                        let rate = sample.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
                        references.append(rateReference(sample, kind: .heartRate, rate: rate))
                    }
                } catch { /* Independent main health rows remain available. */ }
            }
            if !Task.isCancelled {
                do {
                    let samples = try await query(HKObjectType.electrocardiogramType(), predicate: referencePredicate, limit: 50)
                    for case let sample as HKElectrocardiogram in samples {
                        if let quantity = sample.averageHeartRate {
                            references.append(rateReference(sample, kind: .ecg,
                                rate: quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))))
                        }
                    }
                } catch { /* No comparison is produced for unreadable references. */ }
            }
        }
        guard !Task.isCancelled else { return }
        for key in groups.flatMap({ $0.1 }) where next[key] == nil { next[key] = missing }
        rows = next; baseline = newBaseline; rateReferences = references; measuredComparisons = comparisons
        backfillWatchRate()
        message = "已读取可访问记录，不要求手表补测。"
    }
    /// Record the watch latest heart rate against this measurement once,
    /// so the near-N difference history accumulates real pairs. Failure
    /// only loses the statistic, never the report or the archive.
    private func backfillWatchRate() {
        guard let watchRate = numericRow("心率") else { return }
        var changed = false
        for round in input.rounds {
            if (try? PulseLocalArchive.attachWatchRate(round, watchRate: watchRate)) != nil {
                changed = true
            }
        }
        if changed, let entries = try? PulseLocalArchive.load().entries {
            archiveHistory = entries
        }
    }

    private var watchDifferenceHistoryLine: String? {
        let samples = archiveHistory
            .sorted { $0.optical.end < $1.optical.end }
            .compactMap { entry -> (pulseRate: Double, watchRate: Double)? in
                guard let watchRate = entry.watchRate else { return nil }
                return (entry.optical.rate, watchRate)
            }
        return BodyPanorama.watchDifferenceHistoryLine(samples: samples)
    }

    private var watchTrend: PulseReportQuality.WatchTrend? {
        let samples = archiveHistory
            .sorted { $0.optical.end < $1.optical.end }
            .compactMap { entry -> (pulseRate: Double, watchRate: Double)? in
                guard let watchRate = entry.watchRate else { return nil }
                return (entry.optical.rate, watchRate)
            }
        return PulseReportQuality.watchTrend(samples: samples)
    }

    private var medianCoverage: Double? {
        guard !input.rounds.isEmpty else { return nil }
        let values = input.rounds.map(\.coverage).sorted()
        return values[values.count / 2]
    }

    private var qualityTier: PulseReportQuality.Tier {
        let cv = input.rounds.isEmpty ? nil
            : input.rounds.map(\.coefficientOfVariation).sorted()[input.rounds.count / 2]
        return PulseReportQuality.tier(
            roundCount: input.rounds.count, spread: input.spread,
            intervalCV: cv, coverage: medianCoverage)
    }

    // MARK: - Build 76 report deepening

    private var medianIntervalCV: Double? {
        guard !input.rounds.isEmpty else { return nil }
        return input.rounds.map(\.coefficientOfVariation)
            .sorted()[input.rounds.count / 2]
    }

    private var priorEntries: [PulseArchive.Entry] {
        let start = input.rounds.map(\.start).min() ?? input.date
        return archiveHistory.filter { $0.optical.end < start }
            .sorted { $0.optical.end < $1.optical.end }
    }

    /// Prior sessions grouped by entries within three hours of each
    /// other, so a three-round session counts once.
    private var priorSessionCount: Int {
        var count = 0
        var lastEnd: Date?
        for entry in priorEntries {
            if let lastEnd,
               entry.optical.end.timeIntervalSince(lastEnd) <= 3 * 3600 {
                // Same session as the previous entry.
            } else {
                count += 1
            }
            lastEnd = entry.optical.end
        }
        return count
    }

    private var baselineBand: PulseReportDeepening.BaselineBand? {
        PulseReportDeepening.baselineBand(
            prior: priorEntries.map { (date: $0.optical.end,
                                       rate: $0.optical.rate) },
            currentRate: input.rate, now: input.date)
    }

    private var previousSessionQuality:
        PulseReportDeepening.SessionQuality? {
        guard let latest = priorEntries.last else { return nil }
        let session = priorEntries.filter {
            latest.optical.end.timeIntervalSince($0.optical.end) <= 3 * 3600
        }
        let rates = session.map(\.optical.rate)
        let spread = rates.count >= 2
            ? (rates.max() ?? 0) - (rates.min() ?? 0) : nil
        let cvs = session.map(\.optical.coefficientOfVariation).sorted()
        let cv = cvs.isEmpty ? nil : cvs[cvs.count / 2]
        return .init(
            tier: PulseReportQuality.tier(
                roundCount: session.count, spread: spread,
                intervalCV: cv, coverage: nil),
            spread: spread, coverage: nil, intervalCV: cv)
    }

    private var deepeningLines: [String] {
        let watchDifference: Double? = {
            guard let rate = input.rate,
                  let watchRate = numericRow("心率") else { return nil }
            return rate - watchRate
        }()
        var lines = PulseReportDeepening.evidence(
            roundCount: input.rounds.count, spread: input.spread,
            coverage: medianCoverage, intervalCV: medianIntervalCV,
            watchDifference: watchDifference,
            priorSessionCount: priorSessionCount,
            questionnaireDone: questionnairePrimary != nil).textLines
        if let band = baselineBand {
            lines += band.textLines
        } else if let shortfall = PulseReportDeepening
            .baselineShortfallLine(
                prior: priorEntries.map { (date: $0.optical.end,
                                           rate: $0.optical.rate) },
                now: input.date) {
            lines.append(shortfall)
        }
        lines += PulseReportDeepening.contradictionLines(
            spread: input.spread, watchDifference: watchDifference,
            deviationFromBaselineMedian: baselineBand?.deviationFromMedian,
            tendencyPrimary: tendency?.primary.name,
            questionnairePrimary: questionnairePrimary)
        lines += PulseReportDeepening.qualityComparisonLines(
            current: .init(tier: qualityTier, spread: input.spread,
                           coverage: medianCoverage,
                           intervalCV: medianIntervalCV),
            previous: previousSessionQuality)
        return lines
    }

    // MARK: - Build 85 pulse deepening phase 3

    /// Archive entries grouped into sessions (rounds within three
    /// hours count once). Historical entries store no coverage, so
    /// their tier tops out at medium; the section says so plainly.
    private var phase3Sessions: [PulseDeepeningPhase3.Session] {
        let sorted = archiveHistory.sorted { $0.optical.end < $1.optical.end }
        var groups: [[PulseArchive.Entry]] = []
        for entry in sorted {
            if let last = groups.last?.last,
               entry.optical.end.timeIntervalSince(last.optical.end) <= 3 * 3600 {
                groups[groups.count - 1].append(entry)
            } else {
                groups.append([entry])
            }
        }
        return groups.map { group in
            let rates = group.map(\.optical.rate).sorted()
            let cvs = group.map(\.optical.coefficientOfVariation).sorted()
            let tier = PulseReportQuality.tier(
                roundCount: group.count,
                spread: rates.count > 1 ? (rates.last ?? 0) - (rates.first ?? 0) : nil,
                intervalCV: cvs.isEmpty ? nil : cvs[cvs.count / 2],
                coverage: nil)
            return PulseDeepeningPhase3.Session(
                date: group.last?.optical.end ?? Date(), tier: tier,
                rate: rates.isEmpty ? nil : rates[rates.count / 2])
        }
    }

    private var phase3Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase3.timeOfDay(
            sessions: sessions, now: Date()).textLines
        if let line = PulseDeepeningPhase3.morningEveningLine(
            sessions: sessions, now: Date()) {
            lines.append(line)
        }
        lines += PulseDeepeningPhase3.qualityTrend(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；可用占比只看手法稳定性，不证明医学准确性。")
        return lines
    }

    @ViewBuilder private var pulsePhase3Section: some View {
        ForEach(Array(phase3Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase3")
    }

    // MARK: - Build 90 pulse deepening phase 4

    private var phase4Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase4.seasonalTrend(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase4.retestRhythm(
            sessions: sessions, now: Date()).textLines
        return lines
    }

    @ViewBuilder private var pulsePhase4Section: some View {
        ForEach(Array(phase4Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase4")
    }

    // MARK: - Build 95 pulse deepening phase 5

    /// Same three-hour grouping as phase 3, keeping each round's
    /// rate so round-to-round spread can be shown per week.
    private var phase5RoundSessions: [PulseDeepeningPhase5.RoundSession] {
        let sorted = archiveHistory.sorted { $0.optical.end < $1.optical.end }
        var groups: [[PulseArchive.Entry]] = []
        for entry in sorted {
            if let last = groups.last?.last,
               entry.optical.end.timeIntervalSince(last.optical.end) <= 3 * 3600 {
                groups[groups.count - 1].append(entry)
            } else {
                groups.append([entry])
            }
        }
        return groups.map { group in
            PulseDeepeningPhase5.RoundSession(
                date: group.last?.optical.end ?? Date(),
                roundRates: group.map(\.optical.rate))
        }
    }

    private var phase5Lines: [String] {
        var lines = PulseDeepeningPhase5.seasonalQualityTrend(
            sessions: phase3Sessions, now: Date()).textLines
        lines += PulseDeepeningPhase5.consistencyCalendar(
            sessions: phase5RoundSessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "质量季节趋势只看手法稳定性。")
        return lines
    }

    @ViewBuilder private var pulsePhase5Section: some View {
        ForEach(Array(phase5Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase5")
    }

    // MARK: - Build 100 pulse deepening phase 6

    private var phase6Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase6.rateAgeDistribution(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase6.qualityAgeDistribution(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "年龄分布只看记录新旧。")
        return lines
    }

    @ViewBuilder private var pulsePhase6Section: some View {
        ForEach(Array(phase6Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase6")
    }

    // MARK: - Build 105 pulse deepening phase 7

    private var phase7Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase7.rateWeeklyCalendar(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase7.qualityWeeklyCalendar(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "周历只看逐周记录构成。")
        return lines
    }

    @ViewBuilder private var pulsePhase7Section: some View {
        ForEach(Array(phase7Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase7")
    }

    // MARK: - Build 110 pulse deepening phase 8

    private var phase8Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase8.rateMonthlyCalendar(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase8.qualityMonthlyCalendar(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "月历只看逐月记录构成。")
        return lines
    }

    @ViewBuilder private var pulsePhase8Section: some View {
        ForEach(Array(phase8Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase8")
    }

    // MARK: - Build 115 pulse deepening phase 9

    private var phase9Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase9.rateQuarterlyCalendar(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase9.qualityQuarterlyCalendar(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "季度只看逐季记录构成。")
        return lines
    }

    @ViewBuilder private var pulsePhase9Section: some View {
        ForEach(Array(phase9Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase9")
    }

    // MARK: - Build 120 pulse deepening phase 10

    private var phase10Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase10.rateYearlyCalendar(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase10.qualityYearlyCalendar(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "年度只看逐年记录构成。")
        return lines
    }

    @ViewBuilder private var pulsePhase10Section: some View {
        ForEach(Array(phase10Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase10")
    }

    // MARK: - Build 125 pulse deepening phase 11

    private var phase11Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase11.rateDaypart(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase11.qualityDaypart(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "时段只看全部记录的晨、午、晚、夜构成。")
        return lines
    }

    @ViewBuilder private var pulsePhase11Section: some View {
        ForEach(Array(phase11Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase11")
    }

    // MARK: - Build 130 pulse deepening phase 12

    private var phase12Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase12.rateWeekdayWeekend(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase12.qualityWeekdayWeekend(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "工作日周末只按星期几分，节假日和调休不识别。")
        return lines
    }

    @ViewBuilder private var pulsePhase12Section: some View {
        ForEach(Array(phase12Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase12")
    }

    // MARK: - Build 135 pulse deepening phase 13

    private var phase13Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase13.rateWeekday(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase13.qualityWeekday(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "星期几只按周一到周日分，节假日和调休不识别。")
        return lines
    }

    @ViewBuilder private var pulsePhase13Section: some View {
        ForEach(Array(phase13Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase13")
    }

    // MARK: - Build 140 pulse deepening phase 14

    private var phase14Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase14.rateMonth(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase14.qualityMonth(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "月份按一月到十二月分，不同年份的同月合并。")
        return lines
    }

    @ViewBuilder private var pulsePhase14Section: some View {
        ForEach(Array(phase14Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase14")
    }

    // MARK: - Build 145 pulse deepening phase 15

    private var phase15Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase15.rateRolling30(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase15.qualityRolling30(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近30天与此前30天是滚动窗口，今天不进对照。")
        return lines
    }

    @ViewBuilder private var pulsePhase15Section: some View {
        ForEach(Array(phase15Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase15")
    }

    // MARK: - Build 150 pulse deepening phase 16

    private var phase16Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase16.rateRolling7(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase16.qualityRolling7(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近7天与此前7天是滚动短窗，今天不进对照，"
            + "记录少时中位数和占比更易被单次左右。")
        return lines
    }

    @ViewBuilder private var pulsePhase16Section: some View {
        ForEach(Array(phase16Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase16")
    }

    // MARK: - Build 155 pulse deepening phase 17

    private var phase17Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase17.rateRolling14(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase17.qualityRolling14(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近14天与此前14天是滚动窗口，今天不进对照，"
            + "14天窗比7天通常记录更多、稍稳一些，"
            + "又比30天更贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase17Section: some View {
        ForEach(Array(phase17Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase17")
    }

    // MARK: - Build 160 pulse deepening phase 18

    private var phase18Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase18.rateRolling21(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase18.qualityRolling21(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近21天与此前21天是滚动窗口，今天不进对照，"
            + "21天窗介于14天与30天之间，"
            + "比14天通常记录更多、稍稳一些，"
            + "又比30天更贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase18Section: some View {
        ForEach(Array(phase18Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase18")
    }

    // MARK: - Build 165 pulse deepening phase 19

    private var phase19Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase19.rateRolling28(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase19.qualityRolling28(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近28天与此前28天是滚动窗口，今天不进对照，"
            + "28天约四周，窗口介于21天与30天之间，"
            + "比21天通常记录更多、稍稳一些，"
            + "又比30天略贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase19Section: some View {
        ForEach(Array(phase19Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase19")
    }

    // MARK: - Build 170 pulse deepening phase 20

    private var phase20Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase20.rateRolling35(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase20.qualityRolling35(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近35天与此前35天是滚动窗口，今天不进对照，"
            + "35天约五周，比28天通常记录更多、稍稳一些，"
            + "但不如短窗口贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase20Section: some View {
        ForEach(Array(phase20Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase20")
    }

    // MARK: - Build 175 pulse deepening phase 21

    private var phase21Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase21.rateRolling42(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase21.qualityRolling42(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近42天与此前42天是滚动窗口，今天不进对照，"
            + "42天约六周，比35天通常记录更多、稍稳一些，"
            + "但不如短窗口贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase21Section: some View {
        ForEach(Array(phase21Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase21")
    }

    // MARK: - Build 180 pulse deepening phase 22

    private var phase22Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase22.rateRolling49(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase22.qualityRolling49(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近49天与此前49天是滚动窗口，今天不进对照，"
            + "49天约七周，比42天通常记录更多、稍稳一些，"
            + "但不如短窗口贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase22Section: some View {
        ForEach(Array(phase22Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase22")
    }

    // MARK: - Build 185 pulse deepening phase 23

    private var phase23Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase23.rateRolling56(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase23.qualityRolling56(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近56天与此前56天是滚动窗口，今天不进对照，"
            + "56天约八周，窗口更长，比49天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase23Section: some View {
        ForEach(Array(phase23Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase23")
    }

    // MARK: - Build 190 pulse deepening phase 24

    private var phase24Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase24.rateRolling63(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase24.qualityRolling63(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近63天与此前63天是滚动窗口，今天不进对照，"
            + "63天约九周，窗口更长，比56天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase24Section: some View {
        ForEach(Array(phase24Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase24")
    }

    // MARK: - Build 195 pulse deepening phase 25

    private var phase25Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase25.rateRolling70(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase25.qualityRolling70(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近70天与此前70天是滚动窗口，今天不进对照，"
            + "70天约十周，窗口更长，比63天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase25Section: some View {
        ForEach(Array(phase25Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase25")
    }

    // MARK: - Build 200 pulse deepening phase 26

    private var phase26Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase26.rateRolling77(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase26.qualityRolling77(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近77天与此前77天是滚动窗口，今天不进对照，"
            + "77天约十一周，窗口更长，比70天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase26Section: some View {
        ForEach(Array(phase26Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase26")
    }

    // MARK: - Build 205 pulse deepening phase 27

    private var phase27Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase27.qualityRolling84(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase27.rateRolling84(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近84天与此前84天是滚动窗口，今天不进对照，"
            + "84天约十二周，窗口更长，比77天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase27Section: some View {
        ForEach(Array(phase27Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase27")
    }

    // MARK: - Build 210 pulse deepening phase 28

    private var phase28Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase28.qualityRolling91(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase28.rateRolling91(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近91天与此前91天是滚动窗口，今天不进对照，"
            + "91天约十三周，窗口更长，比84天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase28Section: some View {
        ForEach(Array(phase28Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase28")
    }

    // MARK: - Build 215 pulse deepening phase 29

    private var phase29Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase29.qualityRolling98(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase29.rateRolling98(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近98天与此前98天是滚动窗口，今天不进对照，"
            + "98天约十四周，窗口更长，比91天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase29Section: some View {
        ForEach(Array(phase29Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase29")
    }

    // MARK: - Build 220 pulse deepening phase 30

    private var phase30Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase30.qualityRolling105(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase30.rateRolling105(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近105天与此前105天是滚动窗口，今天不进对照，"
            + "105天约十五周，窗口更长，比98天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase30Section: some View {
        ForEach(Array(phase30Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase30")
    }

    // MARK: - Build 225 pulse deepening phase 31

    private var phase31Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase31.qualityRolling112(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase31.rateRolling112(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近112天与此前112天是滚动窗口，今天不进对照，"
            + "112天约十六周，窗口更长，比105天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase31Section: some View {
        ForEach(Array(phase31Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase31")
    }

    // MARK: - Build 230 pulse deepening phase 32

    private var phase32Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase32.qualityRolling119(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase32.rateRolling119(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近119天与此前119天是滚动窗口，今天不进对照，"
            + "119天约十七周，窗口更长，比112天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase32Section: some View {
        ForEach(Array(phase32Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase32")
    }

    // MARK: - Build 235 pulse deepening phase 33

    private var phase33Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase33.qualityRolling126(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase33.rateRolling126(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近126天与此前126天是滚动窗口，今天不进对照，"
            + "126天约十八周，窗口更长，比119天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase33Section: some View {
        ForEach(Array(phase33Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase33")
    }

    // MARK: - Build 240 pulse deepening phase 34

    private var phase34Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase34.qualityRolling133(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase34.rateRolling133(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近133天与此前133天是滚动窗口，今天不进对照，"
            + "133天约十九周，窗口更长，比126天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase34Section: some View {
        ForEach(Array(phase34Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase34")
    }

    // MARK: - Build 245 pulse deepening phase 35

    private var phase35Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase35.qualityRolling140(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase35.rateRolling140(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近140天与此前140天是滚动窗口，今天不进对照，"
            + "140天约二十周，窗口更长，比133天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase35Section: some View {
        ForEach(Array(phase35Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase35")
    }

    // MARK: - Build 250 pulse deepening phase 36

    private var phase36Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase36.qualityRolling147(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase36.rateRolling147(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近147天与此前147天是滚动窗口，今天不进对照，"
            + "147天约二十一周，窗口更长，比140天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase36Section: some View {
        ForEach(Array(phase36Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase36")
    }

    // MARK: - Build 255 pulse deepening phase 37

    private var phase37Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase37.qualityRolling154(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase37.rateRolling154(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近154天与此前154天是滚动窗口，今天不进对照，"
            + "154天约二十二周，窗口更长，比147天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase37Section: some View {
        ForEach(Array(phase37Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase37")
    }

    // MARK: - Build 260 pulse deepening phase 38

    private var phase38Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase38.qualityRolling161(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase38.rateRolling161(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近161天与此前161天是滚动窗口，今天不进对照，"
            + "161天约二十三周，窗口更长，比154天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase38Section: some View {
        ForEach(Array(phase38Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase38")
    }

    // MARK: - Build 265 pulse deepening phase 39

    private var phase39Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase39.qualityRolling168(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase39.rateRolling168(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近168天与此前168天是滚动窗口，今天不进对照，"
            + "168天约二十四周，窗口更长，比161天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase39Section: some View {
        ForEach(Array(phase39Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase39")
    }

    // MARK: - Build 270 pulse deepening phase 40

    private var phase40Lines: [String] {
        let sessions = phase3Sessions
        var lines = PulseDeepeningPhase40.qualityRolling175(
            sessions: sessions, now: Date()).textLines
        lines += PulseDeepeningPhase40.rateRolling175(
            sessions: sessions, now: Date()).textLines
        lines.append("历史记录未保存指尖覆盖率，质量等级最高只到中；"
            + "近175天与此前175天是滚动窗口，今天不进对照，"
            + "175天约二十五周，窗口更长，比168天通常记录更多、"
            + "稍稳一些，但更不贴近最近。")
        return lines
    }

    @ViewBuilder private var pulsePhase40Section: some View {
        ForEach(Array(phase40Lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-deepening-phase40")
    }

    @ViewBuilder private var deepeningSection: some View {
        ForEach(Array(deepeningLines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.subheadline)
        }
        .accessibilityIdentifier("pulse-report-deepening")
    }

    private var daysSincePrevious: Int? {
        let start = input.rounds.map(\.start).min() ?? input.date
        guard let previous = archiveHistory
            .filter({ $0.optical.end < start })
            .max(by: { $0.optical.end < $1.optical.end }) else { return nil }
        let calendar = Calendar.current
        return calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: previous.optical.end),
            to: calendar.startOfDay(for: start)).day
    }

    private func rateReference(_ sample: HKSample, kind: PulseRateReferenceReview.Kind, rate: Double) -> PulseRateReferenceReview.Reference {
        .init(id: sample.uuid, kind: kind, rate: rate, start: sample.startDate, end: sample.endDate,
              source: PulseEvidenceReview.healthSource(deviceModel: sample.device?.model, manufacturer: sample.device?.manufacturer,
                manuallyEntered: sample.metadata?[HKMetadataKeyWasUserEntered] as? Bool == true), sourceLabel: label(sample))
    }
    private func query(_ type: HKSampleType,predicate: NSPredicate,limit: Int) async throws -> [HKSample] {
        try await withCheckedThrowingContinuation { continuation in
            store.execute(HKSampleQuery(sampleType:type,predicate:predicate,limit:limit,
                sortDescriptors:[NSSortDescriptor(key:HKSampleSortIdentifierEndDate,ascending:false)]) { _,samples,error in
                if let error { continuation.resume(throwing:error) }
                else { continuation.resume(returning:samples ?? []) }
            })
        }
    }
}
