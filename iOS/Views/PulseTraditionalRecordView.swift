import SwiftUI
import HealthCore

private typealias TCM = PulseTraditionalRecord

/// Protected, local files only. Read failures never become an empty write.
enum PulseTraditionalStore {
    static func url(_ file: String) throws -> URL {
        var folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("PulseTraditional", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder.appendingPathComponent(file)
    }
    static func read<T: Codable>(_ file: String, as type: T.Type) throws -> [T] {
        do { return try JSONDecoder().decode([T].self, from: Data(contentsOf: url(file))) }
        catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError { return [] }
    }
    static func write<T: Codable>(_ records: [T], to file: String) throws {
        try JSONEncoder().encode(records).write(to: url(file), options: [.atomic, .completeFileProtection])
    }
}

struct PulsePalpationView: View {
    @State private var observer = TCM.Observer.selfObservation
    @State private var side = TCM.Side.left
    @State private var position = TCM.Position.guan
    @State private var depth = TCM.Depth.middle
    @State private var felt: TCM.Felt?
    @State private var terms = Set<String>()
    @State private var note = ""
    @State private var draft: [TCM.Site: TCM.Observation] = [:]
    @State private var records: [TCM.Palpation] = []
    @State private var message: String?
    @State private var pendingDelete: UUID?
    private let file = "palpation-v1.json"
    private var site: TCM.Site { .init(side: side, position: position, depth: depth) }
    var body: some View {
        Form {
            Section("双腕寸关尺 · 人工记录") {
                Text("传统切诊涉及每腕寸关尺及不同按压深度。手机相机和 Watch 不具备压力/部位传感器；这里只记录人工观察或专业人员结论，不提供自行诊断。").font(.footnote)
                Picker("观察来源", selection: $observer) {
                    ForEach(TCM.Observer.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.disabled(!draft.isEmpty)
                Text("已记录位置后固定观察来源；保存后可新建另一种来源的记录。").font(.caption).foregroundStyle(.secondary)
                ProgressView(value: Double(draft.count), total: 18)
                Text("已记录 \(draft.count)/18 个位置，未填不代表正常。").font(.caption)
            }
            Section("选择位置") {
                PulsePalpationMapView(side: $side, position: $position, depth: $depth, recorded: Set(draft.keys))
                Picker("指下感受", selection: $felt) {
                    Text("未记录").tag(nil as TCM.Felt?)
                    ForEach(TCM.Felt.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                }
                if observer == .clinicianReport {
                    NavigationLink {
                        List(PulseKnowledge.entries) { entry in
                            Toggle(entry.name + "脉", isOn: Binding(get: { terms.contains(entry.name) }, set: { flag in
                                if flag { terms.insert(entry.name) } else { terms.remove(entry.name) }
                            }))
                        }.navigationTitle("转录已辨识脉象")
                    } label: { LabeledContent("专业脉象转录", value: terms.sorted().joined(separator: "、")) }
                }
                TextField("人工观察备注", text: $note, axis: .vertical)
                Button("记录此位置") {
                    if let observation = TCM.Observation(felt: felt, terms: observer == .clinicianReport ? Array(terms) : [], note: note) {
                        draft[site] = observation; message = "已加入当前记录。"
                    } else { message = "请选择或填写实际观察。" }
                }
                Button("移除此位置", role: .destructive) { draft.removeValue(forKey: site); loadSite() }
                    .disabled(draft[site] == nil)
            }
            Section("六部三层记录总览") {
                Text("点选部位可回看、修订；空白位置不代表正常。").font(.footnote).foregroundStyle(.secondary)
                ForEach(TCM.Site.all) { site in
                    Button { side = site.side; position = site.position; depth = site.depth; loadSite() } label: {
                        LabeledContent(site.id, value: draft[site].map { $0.felt?.rawValue ?? ($0.terms.isEmpty ? "已备注" : $0.terms.joined(separator: "、")) } ?? "未记录")
                    }.buttonStyle(.plain)
                }
                Button("保存本次切诊记录") {
                    guard let record = TCM.Palpation(date: Date(), observer: observer, sites: draft) else { return }
                    do {
                        var current = try PulseTraditionalStore.read(file, as: TCM.Palpation.self)
                        current.append(record); try PulseTraditionalStore.write(current, to: file)
                        records = current; draft = [:]; loadSite(); message = "切诊记录已保存。"
                    } catch { message = "保存失败，原文件未覆盖。" }
                }.disabled(draft.isEmpty)
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            }
            Section("历史") {
                ForEach(records.reversed()) { record in
                    DisclosureGroup(record.date.formatted() + " · " + record.observer.rawValue) {
                        ForEach(TCM.Site.all) { site in
                            if let observation = record.sites[site] {
                                VStack(alignment: .leading) {
                                    LabeledContent(site.id, value: observation.felt?.rawValue ?? "已记录")
                                    if !observation.terms.isEmpty { Text(observation.terms.joined(separator: "、")) }
                                    if !observation.note.isEmpty { Text(observation.note) }
                                }
                            }
                        }
                        Button("删除记录", role: .destructive) { pendingDelete = record.id }
                    }
                }
            }
            Section("参考") {
                Link("北京中医药大学 · 寸口三部取法", destination: URL(string: "https://www.bucm.edu.cn/kxyj/def22328d3a14268a52a86b17e17864c.htm")!)
                Link("中国医药信息查询平台 · 中医四诊", destination: URL(string: "https://www.dayi.org.cn/term/1143635")!)
            }
        }
        .navigationTitle("寸关尺切诊")
        .onChange(of: site) { _, _ in loadSite() }
        .onChange(of: observer) { _, _ in loadSite() }
        .task { do { records = try PulseTraditionalStore.read(file, as: TCM.Palpation.self) } catch { message = "历史读取失败。" } }
        .confirmationDialog("删除此切诊记录？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("删除", role: .destructive) {
                guard let id = pendingDelete else { return }; pendingDelete = nil
                do {
                    var current = try PulseTraditionalStore.read(file, as: TCM.Palpation.self)
                    current.removeAll { $0.id == id }; try PulseTraditionalStore.write(current, to: file); records = current
                } catch { message = "删除失败，原文件未覆盖。" }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        }
    }
    private func loadSite() {
        felt = draft[site]?.felt; terms = Set(draft[site]?.terms ?? []); note = draft[site]?.note ?? ""
    }
}

struct PulseFourExaminationView: View {
    private let preferredOpticalIDs: [UUID]?
    private let onSaved: (() -> Void)?
    init(preferredOpticalIDs: [UUID]? = nil, onSaved: (() -> Void)? = nil) {
        self.preferredOpticalIDs = preferredOpticalIDs
        self.onSaved = onSaved
    }
    private var selectableOptical: [PulseArchive.Entry] {
        if let preferredOpticalIDs {
            return archive.newestFirst.filter { preferredOpticalIDs.contains($0.id) }
        }
        return Array(archive.newestFirst.prefix(30))
    }
    @State private var observer = TCM.Observer.selfObservation
    @State private var notes: [TCM.Exam: String] = [:]
    @State private var optical: UUID?
    @State private var palpation: UUID?
    @State private var constitution: UUID?
    @State private var constitutions: [ConstitutionStandardScore.Record] = []
    @State private var conclusion = ""
    @State private var archive = PulseArchive()
    @State private var palpations: [TCM.Palpation] = []
    @State private var records: [TCM.FourExam] = []
    @State private var message: String?
    @State private var pendingDelete: UUID?
    private let file = "four-exam-v1.json"
    var body: some View {
        Form {
            Section("望闻问切 · 资料汇总") {
                Text("手动记录真实观察或转录专业人员资料。App 不从舌象、声音、脉率推断证型或处方。").font(.footnote)
                Picker("资料来源", selection: $observer) { ForEach(TCM.Observer.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                ForEach(TCM.Exam.allCases, id: \.self) { exam in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(exam.rawValue).font(.headline)
                        TextField("记录所见所闻或原始结论", text: Binding(get: { notes[exam] ?? "" }, set: { notes[exam] = $0 }), axis: .vertical)
                    }
                }
                if observer == .clinicianReport {
                    TextField("专业人员辨证结论原文（可选）", text: $conclusion, axis: .vertical)
                    Text("只转录既有结论，不由 App 生成或核实。").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("可选关联记录") {
                Picker("光学测量", selection: $optical) {
                    Text("不关联").tag(nil as UUID?)
                    ForEach(selectableOptical) { item in
                        Text(item.optical.start.formatted() + " · " + (item.optical.hand?.rawValue ?? "未标记")).tag(Optional(item.id))
                    }
                }
                if let preferredOpticalIDs {
                    Text(preferredOpticalIDs.isEmpty
                         ? "本次没有可关联的有效光学档案，只能独立保存四诊资料。"
                         : "仅显示本次报告的实际轮次；多轮测量请选择明确关联的一轮。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Picker("人工切诊", selection: $palpation) {
                    Text("不关联").tag(nil as UUID?)
                    ForEach(palpations.reversed().prefix(30)) { item in Text(item.date.formatted()).tag(Optional(item.id)) }
                }
                Picker("体质计分记录", selection: $constitution) {
                    Text("不关联").tag(nil as UUID?)
                    ForEach(ConstitutionStandardScore.partition(constitutions, through: Date()).verified.sorted { $0.date > $1.date }.prefix(30)) { item in
                        Text(item.date.formatted()).tag(Optional(item.id))
                    }
                }
                Text("关联表示资料归组，不表示同一时间或诊断一致。").font(.footnote)
                Button(onSaved == nil ? "保存四诊资料" : "保存并返回身体报告") {
                    if let preferredOpticalIDs, !preferredOpticalIDs.isEmpty {
                        guard let optical, selectableOptical.contains(where: { $0.id == optical }) else {
                            message = "请选择本次报告的一条实际光学记录。"; return
                        }
                        guard notes.values.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) ||
                              palpation != nil ||
                              (observer == .clinicianReport && !conclusion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) else {
                            message = "请填写实际四诊观察、切诊资料或专业转录，不仅保存空关联。"; return
                        }
                    }
                    guard let item = TCM.FourExam(date: Date(), observer: observer, notes: notes, opticalRecordID: optical, palpationRecordID: palpation, constitutionRecordID: constitution, professionalConclusion: observer == .clinicianReport ? conclusion : nil) else { message = "请填写实际资料。"; return }
                    do {
                        var current = try PulseTraditionalStore.read(file, as: TCM.FourExam.self)
                        current.append(item); try PulseTraditionalStore.write(current, to: file)
                        records = current; notes = [:]; optical = nil; palpation = nil; constitution = nil; conclusion = ""; message = "已保存。"
                        onSaved?()
                    } catch { message = "保存失败，原文件未覆盖。" }
                }
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            }
            Section("历史资料") {
                ForEach(records.reversed()) { record in
                    DisclosureGroup(record.date.formatted()) {
                        Text(record.observer.rawValue).font(.caption)
                        ForEach(TCM.Exam.allCases, id: \.self) { exam in
                            if let value = record.notes[exam] { LabeledContent(exam.rawValue, value: value) }
                        }
                        if let id = record.opticalRecordID {
                            if let item = archive.entries.first(where: { $0.id == id }) {
                                NavigationLink("关联光学报告") { PulseReportView(entry: item) }
                            } else { Text("关联光学记录已移除或无法读取。").font(.caption) }
                        }
                        if let id = record.palpationRecordID {
                            Text(palpations.contains(where: { $0.id == id }) ? "已关联人工切诊记录" : "关联切诊记录已移除或无法读取。").font(.caption)
                        }
                        NavigationLink("查看完整脉诊报告") {
                            PulseTCMReportView(record: record,
                                optical: archive.entries.first { $0.id == record.opticalRecordID },
                                palpation: palpations.first { $0.id == record.palpationRecordID },
                                constitution: constitutions.first { $0.id == record.constitutionRecordID })
                        }
                        Button("删除资料", role: .destructive) { pendingDelete = record.id }
                    }
                }
            }
        }
        .navigationTitle("四诊合参记录")
        .onAppear {
            var failed = false
            do { archive = try PulseLocalArchive.load() } catch { archive = PulseArchive(); failed = true }
            do { palpations = try PulseTraditionalStore.read("palpation-v1.json", as: TCM.Palpation.self) } catch { palpations = []; failed = true }
            do { constitutions = try PulseConstitutionScoreStore.read() } catch { constitutions = []; failed = true }
            do { records = try PulseTraditionalStore.read(file, as: TCM.FourExam.self) } catch { records = []; failed = true }
            if let preferredOpticalIDs, preferredOpticalIDs.count == 1,
               let first = selectableOptical.first, optical == nil {
                optical = first.id
            }
            if let selected = optical, !selectableOptical.contains(where: { $0.id == selected }) { optical = nil }
            if failed { message = "部分资料读取失败，不覆盖原文件。" }
        }
        .confirmationDialog("删除此四诊资料？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("删除", role: .destructive) {
                guard let id = pendingDelete else { return }; pendingDelete = nil
                do {
                    var current = try PulseTraditionalStore.read(file, as: TCM.FourExam.self)
                    current.removeAll { $0.id == id }; try PulseTraditionalStore.write(current, to: file); records = current
                } catch { message = "删除失败。" }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        }
    }
}
