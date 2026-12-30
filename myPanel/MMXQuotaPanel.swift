import Foundation
import SwiftUI

// MARK: - Data model

nonisolated struct MMXQuotaResponse: Decodable, Sendable {
    let models: [MMXQuotaModel]

    enum CodingKeys: String, CodingKey {
        case models = "model_remains"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        models = try container.decodeIfPresent([MMXQuotaModel].self, forKey: .models) ?? []
    }
}

nonisolated struct MMXQuotaModel: Decodable, Identifiable, Sendable {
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

struct MMXQuotaPanel: View {
    @ObservedObject var store: QuotaStore
    @Environment(\.panelLanguage) private var language
    let edit: () -> Void

    private var status: QuotaStatus { store.status(for: .miniMax) }
    private var name: String { store.name(for: .miniMax, in: language) }

    private var data: (models: [MMXQuotaModel], fetchedAt: Date)? {
        guard case let .miniMax(quota, fetchedAt) = status.value else { return nil }
        let models = quota.models.filter { $0.name.lowercased() != "video" }
        return (models.filter { $0.name.lowercased() == "general" } + models.filter { $0.name.lowercased() != "general" }, fetchedAt)
    }

    var body: some View {
        QuotaCard(name: name, subtitle: language.text("TokenPlan 配额"), detail: periodText,
                  isRefreshing: status.isRefreshing, refresh: { store.refresh(.miniMax) }, edit: edit) {
            if let data {
                ForEach(Array(data.models.enumerated()), id: \.element.id) { index, model in
                    if index > 0 { Divider() }
                    quotaRow(model, fetchedAt: data.fetchedAt)
                }
            }
            QuotaStatusNote(status: status)
        }
    }

    private func quotaRow(_ model: MMXQuotaModel, fetchedAt: Date) -> some View {
        HStack(spacing: 6) {
            Text(displayName(model))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PanelColors.ink)
                .lineLimit(1)
                .frame(minWidth: 24, maxWidth: 48, alignment: .leading)
                .help(displayName(model))
            QuotaMetric(label: language.text("剩余"), value: model.intervalValue, fraction: model.intervalFraction,
                        labelWidth: 20, barWidth: language == .english ? 42 : 48, valueWidth: 44)
            QuotaMetric(label: language.text("周剩余"), value: model.weeklyValue, fraction: model.weeklyFraction,
                        labelWidth: language == .english ? 46 : 30, barWidth: language == .english ? 42 : 48, valueWidth: 44)
            Spacer(minLength: 0)
            let deadline = model.intervalEnd > 0 ? Date(timeIntervalSince1970: model.intervalEnd)
                : fetchedAt.addingTimeInterval(model.remainsMilliseconds / 1000)
            QuotaReset(deadline: deadline, now: store.now)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func displayName(_ model: MMXQuotaModel) -> String {
        model.name.lowercased() == "general" ? language.text("通用") : model.name
    }

    private var periodText: String? {
        guard let first = data?.models.first, first.weekStart > 0, first.weekEnd > 0 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.dateFormat = "yyyy-MM-dd"
        let start = formatter.string(from: Date(timeIntervalSince1970: first.weekStart))
        let end = formatter.string(from: Date(timeIntervalSince1970: first.weekEnd))
        return "\(start) — \(end)"
    }
}
