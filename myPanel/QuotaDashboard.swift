import SwiftUI

struct QuotaDashboard: View {
    @ObservedObject var store: QuotaStore
    @Environment(\.panelLanguage) private var language
    @State private var editing: QuotaAccount?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("订阅额度")
                codexCard(.codexLocal)
                codexCard(.codexSSH)
                MMXQuotaPanel(store: store) { editing = .miniMax }

                sectionTitle("DeepSeek 余额")
                    .padding(.top, 8)
                VStack(spacing: 0) {
                    ForEach(QuotaAccount.balances) { account in
                        if account != .deepSeek1 { Divider() }
                        balanceRow(account)
                    }
                }
                .quotaCardSurface()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 16)
        }
        .onAppear { store.start() }
        .onDisappear { store.stop() }
        .sheet(item: $editing) { account in
            QuotaAccountEditor(store: store, account: account)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(language.text(title))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(PanelColors.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func codexCard(_ account: QuotaAccount) -> some View {
        let status = store.status(for: account)
        let name = store.name(for: account, in: language)
        let subtitle = language.text(account == .codexSSH ? "SSH · ChatGPT" : "本机 · ChatGPT")
        return QuotaCard(name: name, subtitle: subtitle, detail: nil,
                         isRefreshing: status.isRefreshing, refresh: { store.refresh(account) }, edit: { editing = account }) {
            if case let .codex(quota, fetchedAt) = status.value {
                if let primary = quota.primary { codexRow(primary, fallback: "短周期剩余") }
                if let secondary = quota.secondary {
                    if quota.primary != nil { Divider() }
                    codexRow(secondary, fallback: "长周期剩余")
                }
                let time = fetchedAt.formatted(.dateTime.year().month(.abbreviated).day()
                    .hour().minute().second().locale(language.locale))
                Text(language.text("上次成功刷新 %@", time))
                    .font(.system(size: 10))
                    .monospacedDigit()
                    .foregroundStyle(PanelColors.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
            }
            QuotaStatusNote(status: status, idleMessage: "点击刷新按钮读取额度。")
        }
    }

    private func codexRow(_ window: CodexRateWindow, fallback: String) -> some View {
        HStack(spacing: 8) {
            QuotaMetric(label: windowTitle(window, fallback: fallback), value: "\(window.remainingPercent)%",
                        fraction: Double(window.remainingPercent) / 100, labelWidth: 80, barWidth: 90, valueWidth: 40)
            Spacer(minLength: 0)
            if let reset = window.resetDate { QuotaReset(deadline: reset, now: store.now) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
    }

    private func windowTitle(_ window: CodexRateWindow, fallback: String) -> String {
        guard let minutes = window.windowDurationMins, minutes > 0 else { return language.text(fallback) }
        if minutes == 10_080 { return language.text("周剩余") }
        if minutes.isMultiple(of: 1440) { return language.text("%@ 天剩余", String(minutes / 1440)) }
        if minutes.isMultiple(of: 60) { return language.text("%@ 小时剩余", String(minutes / 60)) }
        return language.text("%@ 分钟剩余", String(minutes))
    }

    private func balanceRow(_ account: QuotaAccount) -> some View {
        let status = store.status(for: account)
        let name = store.name(for: account, in: language)
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(name)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(PanelColors.blue)
                    .lineLimit(1)
                    .help(name)
                Spacer(minLength: 5)
                if case let .deepSeek(balances) = status.value {
                    Text(balances.map { "\($0.currency) \($0.totalBalance)" }.joined(separator: "  ·  "))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(PanelColors.ink)
                        .multilineTextAlignment(.trailing)
                        .layoutPriority(1)
                } else {
                    Text(status.isRefreshing ? language.text("读取中…") : (status.error?.text(in: language) ?? language.text("待刷新")))
                        .font(.system(size: 10))
                        .foregroundStyle(PanelColors.muted)
                        .multilineTextAlignment(.trailing)
                }
                PanelIconButton(symbol: "gearshape", title: language.text("设置 %@", name), size: 22) { editing = account }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            if status.value != nil, status.error != nil { QuotaStatusNote(status: status) }
        }
    }
}

private struct QuotaAccountEditor: View {
    @ObservedObject var store: QuotaStore
    let account: QuotaAccount

    @Environment(\.dismiss) private var dismiss
    @Environment(\.panelLanguage) private var language
    @State private var name = ""
    @State private var source = ""
    @State private var sshIdentity = ""
    @State private var sshProxy = ""
    @State private var key = ""
    @State private var originalKey = ""
    @State private var error: PanelMessage?
    @State private var canSave = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(language.text("额度设置 · %@", language.text(account.defaultName)))
                .font(.headline)
            VStack(alignment: .leading, spacing: 6) {
                Text(language.text("显示名称"))
                TextField(language.text(account.defaultName), text: $name)
                    .accessibilityLabel(language.text("显示名称"))
            }
            if account.acceptsKey {
                VStack(alignment: .leading, spacing: 6) {
                    let label = account == .miniMax ? "Token Plan Key" : "API Key"
                    Text(label)
                    SecureField(language.text(account == .miniMax ? "留空使用本机 mmx 登录" : "粘贴 DeepSeek API Key"), text: $key)
                        .accessibilityLabel(label)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    let label = language.text(account == .codexSSH ? "SSH 地址" : "本机登录目录 (CODEX_HOME)")
                    Text(label)
                    TextField(account.defaultSource, text: $source)
                        .accessibilityLabel(label)
                    Text(language.text(account == .codexSSH ? "使用免密 SSH 和远端 Codex 的 ChatGPT 登录。" : "使用本机 Codex 的 ChatGPT 登录。"))
                        .font(.caption)
                        .foregroundStyle(PanelColors.muted)
                }
                if account == .codexSSH {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(language.text("SSH 私钥路径（可选）"))
                        TextField(language.text("留空沿用本机 SSH 配置"), text: $sshIdentity)
                            .accessibilityLabel(language.text("SSH 私钥路径"))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        let label = language.text("远端 HTTP 代理（可选）")
                        Text(label)
                        TextField("http://127.0.0.1:7890", text: $sshProxy)
                            .accessibilityLabel(label)
                    }
                }
            }
            if let error {
                Text(error.text(in: language))
                    .font(.caption)
                    .foregroundStyle(PanelColors.danger)
            }
            HStack {
                Spacer()
                Button(language.text("取消")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(language.text("保存")) { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(20)
        .frame(width: 380)
        .onAppear {
            let settings = store.settings(for: account)
            name = store.customName(for: account) ?? ""
            source = settings.source.isEmpty ? account.defaultSource : settings.source
            sshIdentity = settings.sshIdentity ?? ""
            sshProxy = settings.sshProxy ?? ""
            do {
                key = try store.key(for: account)
                originalKey = key
                canSave = true
            } catch {
                self.error = (error as? QuotaReadError)?.message ?? PanelMessage("无法读取钥匙串中的 API Key。")
            }
        }
    }

    private func save() {
        do {
            let settings = QuotaAccountSettings(name: name, source: source == account.defaultSource ? "" : source,
                                                sshIdentity: sshIdentity, sshProxy: sshProxy)
            try store.save(account, settings: settings, key: key, originalKey: originalKey)
            dismiss()
        } catch {
            self.error = (error as? QuotaReadError)?.message ?? PanelMessage("无法保存额度设置。")
        }
    }
}

struct QuotaCard<Content: View>: View {
    @Environment(\.panelLanguage) private var language
    let name: String
    let subtitle: String
    let detail: String?
    let isRefreshing: Bool
    let refresh: () -> Void
    let edit: (() -> Void)?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Text(name)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(PanelColors.blue)
                    .lineLimit(1)
                    .help(name)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelColors.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let detail {
                    Text(detail)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(PanelColors.muted)
                        .lineLimit(1)
                }
                PanelIconButton(symbol: "arrow.clockwise", title: language.text("刷新 %@", name), size: 22, action: refresh)
                    .disabled(isRefreshing)
                if let edit {
                    PanelIconButton(symbol: "gearshape", title: language.text("设置 %@", name), size: 22, action: edit)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            Divider()
            content()
        }
        .quotaCardSurface()
    }
}

struct QuotaStatusNote: View {
    @Environment(\.panelLanguage) private var language
    let status: QuotaStatus
    var idleMessage = "待刷新"

    var body: some View {
        if status.value == nil || status.error != nil {
            HStack(spacing: 6) {
                if status.isRefreshing {
                    ProgressView().controlSize(.mini)
                } else if status.error != nil {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(PanelColors.danger)
                        .accessibilityHidden(true)
                }
                Text(message)
                    .foregroundStyle(PanelColors.muted)
                Spacer(minLength: 0)
            }
            .font(.system(size: 10))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
    }

    private var message: String {
        if status.isRefreshing { return language.text("读取中…") }
        guard let error = status.error?.text(in: language) else { return language.text(idleMessage) }
        return status.value == nil ? error : language.text("上次数据 · %@", error)
    }
}

struct QuotaMetric: View {
    let label: String
    let value: String
    let fraction: Double
    let labelWidth: CGFloat
    let barWidth: CGFloat
    let valueWidth: CGFloat

    private var isLow: Bool { fraction < 0.2 }

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PanelColors.muted)
                .frame(width: labelWidth, alignment: .leading)
                .lineLimit(1)
            Capsule()
                .fill(PanelColors.line.opacity(0.62))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(isLow ? PanelColors.danger : PanelColors.success)
                        .frame(width: barWidth * min(max(fraction, 0), 1))
                }
                .frame(width: barWidth, height: 6)
                .accessibilityHidden(true)
            Text(value)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(isLow ? PanelColors.danger : PanelColors.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: valueWidth, alignment: .leading)
        }
        .frame(height: 24)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
    }
}

struct QuotaReset: View {
    @Environment(\.panelLanguage) private var language
    let deadline: Date
    let now: Date

    var body: some View {
        HStack(spacing: 4) {
            Text(language.text("重置"))
                .foregroundStyle(PanelColors.muted)
            Text(countdown)
                .fontDesign(.monospaced)
                .foregroundStyle(PanelColors.accent)
        }
        .font(.system(size: 10, weight: .medium))
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var countdown: String {
        let seconds = max(0, deadline.timeIntervalSince(now))
        let minutes = Int(ceil(seconds / 60))
        let hours = minutes / 60
        if hours >= 24 { return "\(hours / 24)d \(hours % 24)h" }
        if hours > 0 { return "\(hours)h \(minutes % 60)m" }
        return "\(minutes)m"
    }
}

extension View {
    func quotaCardSurface() -> some View {
        background(PanelColors.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(PanelColors.line).allowsHitTesting(false) }
    }
}
