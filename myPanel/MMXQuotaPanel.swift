import Combine
import Foundation
import SwiftUI

// MARK: - Data model

struct MMXQuotaResponse: Decodable {
    let models: [MMXQuotaModel]

    enum CodingKeys: String, CodingKey {
        case models = "model_remains"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        models = try container.decodeIfPresent([MMXQuotaModel].self, forKey: .models) ?? []
    }
}

struct MMXQuotaModel: Decodable, Identifiable {
    let name: String
    let intervalStart: TimeInterval
    let intervalEnd: TimeInterval
    let remainsMilliseconds: TimeInterval
    let intervalTotal: Int
    let intervalUsed: Int
    let weekTotal: Int
    let weekUsed: Int
    let weekStart: TimeInterval
    let weekEnd: TimeInterval
    let intervalRemainingPercent: Int
    let weekRemainingPercent: Int

    var id: String { name }

    private enum CodingKeys: String, CodingKey {
        case name = "model_name"
        case intervalStart = "start_time"
        case intervalEnd = "end_time"
        case remainsMilliseconds = "remains_time"
        case intervalTotal = "current_interval_total_count"
        case intervalUsed = "current_interval_usage_count"
        case weekTotal = "current_weekly_total_count"
        case weekUsed = "current_weekly_usage_count"
        case weekStart = "weekly_start_time"
        case weekEnd = "weekly_end_time"
        case intervalRemainingPercent = "current_interval_remaining_percent"
        case weekRemainingPercent = "current_weekly_remaining_percent"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        intervalStart = Self.milliseconds(try c.decodeIfPresent(Double.self, forKey: .intervalStart))
        intervalEnd = Self.milliseconds(try c.decodeIfPresent(Double.self, forKey: .intervalEnd))
        remainsMilliseconds = try c.decodeIfPresent(Double.self, forKey: .remainsMilliseconds) ?? 0
        intervalTotal = try c.decodeIfPresent(Int.self, forKey: .intervalTotal) ?? 0
        intervalUsed = try c.decodeIfPresent(Int.self, forKey: .intervalUsed) ?? 0
        weekTotal = try c.decodeIfPresent(Int.self, forKey: .weekTotal) ?? 0
        weekUsed = try c.decodeIfPresent(Int.self, forKey: .weekUsed) ?? 0
        weekStart = Self.milliseconds(try c.decodeIfPresent(Double.self, forKey: .weekStart))
        weekEnd = Self.milliseconds(try c.decodeIfPresent(Double.self, forKey: .weekEnd))
        intervalRemainingPercent = try c.decodeIfPresent(Int.self, forKey: .intervalRemainingPercent) ?? 0
        weekRemainingPercent = try c.decodeIfPresent(Int.self, forKey: .weekRemainingPercent) ?? 0
    }

    private static func milliseconds(_ value: Double?) -> TimeInterval {
        (value ?? 0) / 1000
    }

    var intervalRemaining: Int { max(0, intervalTotal - intervalUsed) }
    var weeklyRemaining: Int { max(0, weekTotal - weekUsed) }

    var intervalFraction: Double {
        intervalTotal > 0 ? Double(intervalRemaining) / Double(intervalTotal) : Double(intervalRemainingPercent) / 100
    }

    var weeklyFraction: Double {
        weekTotal > 0 ? Double(weeklyRemaining) / Double(weekTotal) : Double(weekRemainingPercent) / 100
    }

    var intervalValue: String {
        intervalTotal > 0 ? "\(intervalRemaining) / \(intervalTotal)" : "\(intervalRemainingPercent)%"
    }

    var weeklyValue: String {
        weekTotal > 0 ? "\(weeklyRemaining) / \(weekTotal)" : "\(weekRemainingPercent)%"
    }

    var intervalTag: String {
        let hours = Int(round((intervalEnd - intervalStart) / 3600))
        return hours >= 24 ? "\(hours / 24)d" : "\(max(hours, 1))h"
    }
}

// MARK: - Store

@MainActor
final class MMXQuotaStore: ObservableObject {
    @Published private(set) var response: MMXQuotaResponse?
    @Published private(set) var isRefreshing = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var fetchedAt = Date()
    @Published private(set) var now = Date()

    private var autoRefreshTimer: Timer?
    private var countdownTimer: Timer?

    /// 启动一次加载并建立应用级定时器；Timer 由 store 持有，避免随视图重绘被重置。
    func start() {
        guard autoRefreshTimer == nil else { return }
        refresh()

        let refreshTimer = Timer(timeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        refreshTimer.tolerance = 5
        RunLoop.main.add(refreshTimer, forMode: .common)
        autoRefreshTimer = refreshTimer

        let clockTimer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        clockTimer.tolerance = 2
        RunLoop.main.add(clockTimer, forMode: .common)
        countdownTimer = clockTimer
    }

    func stop() {
        autoRefreshTimer?.invalidate()
        autoRefreshTimer = nil
        countdownTimer?.invalidate()
        countdownTimer = nil
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        errorMessage = nil

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let commandResult: Result<Data, Error>
            do {
                commandResult = .success(try Self.runQuotaCommand())
            } catch {
                commandResult = .failure(error)
            }

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isRefreshing = false
                switch commandResult {
                case .failure(let error):
                    self.errorMessage = Self.describe(error)
                case .success(let data):
                    do {
                        self.response = try JSONDecoder().decode(MMXQuotaResponse.self, from: data)
                        self.fetchedAt = Date()
                        self.now = Date()
                    } catch {
                        self.errorMessage = Self.describe(error)
                    }
                }
            }
        }
    }

    func tick() {
        now = Date()
    }

    func resetDeadline(for model: MMXQuotaModel) -> Date {
        fetchedAt.addingTimeInterval(model.remainsMilliseconds / 1000)
    }

    private static func describe(_ error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return "读取失败：\(error.localizedDescription)"
    }

    nonisolated private static func resolveNodeDirectory() -> String? {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        var candidates: [String] = []

        if let path = ProcessInfo.processInfo.environment["PATH"] {
            candidates.append(contentsOf: path.split(separator: ":").map(String.init))
        }
        candidates.append(contentsOf: [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            home + "/.workbuddy/binaries/node/current/bin"
        ])

        let versionRoots = [
            home + "/.workbuddy/binaries/node/versions",
            home + "/.nvm/versions/node",
            home + "/.local/share/mise/installs/node"
        ]
        for root in versionRoots {
            guard let entries = try? fm.contentsOfDirectory(atPath: root) else { continue }
            candidates.append(contentsOf: entries
                .map { root + "/" + $0 + "/bin" }
                .sorted { ($0 as NSString).compare($1, options: [.numeric]) == .orderedDescending })
        }

        return candidates.first { fm.isExecutableFile(atPath: $0 + "/node") }
    }

    nonisolated private static func runQuotaCommand() throws -> Data {
        let process = Process()
        let candidates = [
            NSHomeDirectory() + "/.local/bin/mmx",
            "/opt/homebrew/bin/mmx",
            "/usr/local/bin/mmx"
        ]
        if let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = ["quota"]
        } else {
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["mmx", "quota"]
        }

        // GUI 启动的 App 不会继承 shell 的 PATH，mmx 的 shebang 依赖 env node，需显式补齐。
        var environment = ProcessInfo.processInfo.environment
        if environment["HOME"] == nil { environment["HOME"] = NSHomeDirectory() }
        if let nodeDirectory = Self.resolveNodeDirectory() {
            let base = environment["PATH"] ?? ""
            environment["PATH"] = ([nodeDirectory, base, "/usr/bin", "/bin", "/usr/sbin", "/sbin"])
                .filter { !$0.isEmpty }
                .joined(separator: ":")
        }
        process.environment = environment

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let output = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw QuotaCommandError.failed(output.isEmpty ? "退出码 \(process.terminationStatus)" : output)
        }
        return data
    }
}

enum QuotaCommandError: LocalizedError {
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .failed(let detail): return "mmx quota 执行失败：\(detail)"
        }
    }
}

// MARK: - View

struct MMXQuotaPanel: View {
    @ObservedObject var store: MMXQuotaStore
    let compact: Bool

    var body: some View {
        Group {
            if compact { compactBody } else { fullBody }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("MINIMAX TokenPlan 配额面板")
    }

    private var orderedModels: [MMXQuotaModel] {
        let all = store.response?.models ?? []
        return all
            .filter { $0.name.lowercased() != "video" }
            .sorted { Self.sortIndex($0.name) < Self.sortIndex($1.name) }
    }

    private static func sortIndex(_ name: String) -> Int {
        switch name.lowercased() {
        case "general": return 0
        case "video": return 1
        default: return 2
        }
    }

    private static func displayName(_ name: String) -> String {
        switch name.lowercased() {
        case "general": return "通用"
        case "video": return "视频"
        default: return name
        }
    }

    private var compactBody: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("MINIMAX")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(PanelColors.blue)
            if orderedModels.isEmpty {
                Text(store.isRefreshing ? "读取中…" : (store.errorMessage ?? "配额不可用"))
                    .font(.system(size: 9))
                    .foregroundStyle(PanelColors.muted)
                    .lineLimit(2)
            } else {
                ForEach(orderedModels) { model in
                    HStack(spacing: 4) {
                        Text(Self.displayName(model.name))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(PanelColors.ink)
                        Spacer(minLength: 2)
                        Text(model.intervalValue)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(model.intervalFraction < 0.2 ? PanelColors.danger : PanelColors.success)
                    }
                    .lineLimit(1)
                }
            }
        }
        .frame(width: 104, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(PanelColors.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(PanelColors.line) }
    }

    private var fullBody: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Text("MINIMAX")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(PanelColors.blue)
                Text("TokenPlan 配额面板")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelColors.muted)
                Spacer(minLength: 4)
                if let period = periodText {
                    Text(period)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(PanelColors.muted)
                        .lineLimit(1)
                }
                PanelIconButton(
                    symbol: "arrow.clockwise",
                    title: "刷新 MINIMAX 配额",
                    size: 20,
                    action: { store.refresh() }
                )
                .disabled(store.isRefreshing)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Divider()

            VStack(spacing: 0) {
                if orderedModels.isEmpty {
                    HStack {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 11))
                            .foregroundStyle(store.isRefreshing ? PanelColors.muted : PanelColors.danger)
                        Text(store.isRefreshing ? "正在读取 mmx quota…" : (store.errorMessage ?? "暂无配额数据"))
                            .font(.system(size: 10))
                            .foregroundStyle(PanelColors.muted)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                } else {
                    ForEach(Array(orderedModels.enumerated()), id: \.element.id) { index, model in
                        quotaRow(model)
                        if index < orderedModels.count - 1 { Divider() }
                    }
                }
            }
        }
        .frame(width: 393, alignment: .leading)
        .background(PanelColors.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(PanelColors.line) }
    }

    private func quotaRow(_ model: MMXQuotaModel) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(Self.displayName(model.name))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PanelColors.ink)
                .frame(width: 24, height: 24, alignment: .leading)

            QuotaMetric(
                label: "剩余", value: model.intervalValue, fraction: model.intervalFraction,
                labelWidth: 20, barWidth: 52, valueWidth: 44
            )
            QuotaMetric(
                label: "周剩余", value: model.weeklyValue, fraction: model.weeklyFraction,
                labelWidth: 28, barWidth: 52, valueWidth: 44
            )

            let countdown = countdownParts(for: model)
            HStack(alignment: .center, spacing: 3) {
                Text("重置")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelColors.muted)
                    .frame(width: 20, height: 24, alignment: .leading)
                Text(countdown.hours > 0 ? "\(countdown.hours)h" : "")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PanelColors.accent)
                    .frame(width: 18, height: 24, alignment: .trailing)
                Text("\(countdown.minutes)m")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(PanelColors.muted)
                    .frame(width: 20, height: 24, alignment: .trailing)
            }
            .frame(width: 66, height: 24, alignment: .trailing)
            .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private var periodText: String? {
        guard let first = orderedModels.first, first.weekStart > 0, first.weekEnd > 0 else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return "周期：\(formatter.string(from: Date(timeIntervalSince1970: first.weekStart))) — \(formatter.string(from: Date(timeIntervalSince1970: first.weekEnd)))"
    }

    private func countdownParts(for model: MMXQuotaModel) -> (hours: Int, minutes: Int) {
        let seconds = max(0, store.resetDeadline(for: model).timeIntervalSince(store.now))
        let totalMinutes = max(0, Int(ceil(seconds / 60)))
        return (totalMinutes / 60, totalMinutes % 60)
    }
}

private struct QuotaMetric: View {
    let label: String
    let value: String
    let fraction: Double
    let labelWidth: CGFloat
    let barWidth: CGFloat
    let valueWidth: CGFloat

    private var isLow: Bool { fraction < 0.2 }

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PanelColors.muted)
                .frame(width: labelWidth, height: 24, alignment: .leading)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(PanelColors.line.opacity(0.62))
                Capsule()
                    .fill(isLow ? PanelColors.danger : PanelColors.success)
                    .frame(width: barWidth * min(max(fraction, 0), 1))
            }
            .frame(width: barWidth, height: 6, alignment: .center)
            Text(value)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(isLow ? PanelColors.danger : PanelColors.ink)
                .frame(width: valueWidth, height: 24, alignment: .leading)
                .lineLimit(1)
        }
        .frame(height: 24, alignment: .center)
        .fixedSize(horizontal: true, vertical: false)
    }
}
