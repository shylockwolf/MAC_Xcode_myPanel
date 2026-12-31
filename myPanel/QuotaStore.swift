import Combine
import Foundation
import Security

enum QuotaAccount: String, CaseIterable, Identifiable {
    case codexLocal, codexSSH, miniMax, deepSeek1, deepSeek2, deepSeek3

    static let subscriptions: [Self] = [.codexLocal, .codexSSH, .miniMax]
    static let balances: [Self] = [.deepSeek1, .deepSeek2, .deepSeek3]
    static let automaticRefreshAccounts: [Self] = [.miniMax] + balances

    var id: String { rawValue }

    var defaultName: String {
        switch self {
        case .codexLocal: return "Codex 本机"
        case .codexSSH: return "Codex SSH"
        case .miniMax: return "MINIMAX"
        case .deepSeek1: return "DeepSeek 1"
        case .deepSeek2: return "DeepSeek 2"
        case .deepSeek3: return "DeepSeek 3"
        }
    }

    var defaultSource: String {
        switch self {
        case .codexLocal: return ProcessInfo.processInfo.environment["CODEX_HOME"] ?? "~/.codex"
        case .codexSSH: return "apple@100.97.111.51"
        default: return ""
        }
    }

    var acceptsKey: Bool { self != .codexLocal && self != .codexSSH }
}

struct QuotaAccountSettings: Codable {
    var name: String = ""
    var source: String = ""
    var sshIdentity: String?
    var sshProxy: String?
}

enum QuotaValue {
    case codex(CodexQuota, fetchedAt: Date)
    case miniMax(MMXQuotaResponse, fetchedAt: Date)
    case deepSeek([DeepSeekBalance])
}

struct QuotaStatus {
    var value: QuotaValue?
    var error: PanelMessage?
    var request: UUID?

    var isRefreshing: Bool { request != nil }
}

@MainActor
final class QuotaStore: ObservableObject {
    @Published private(set) var now = Date()
    @Published private var statuses: [QuotaAccount: QuotaStatus] = [:]
    @Published private var settings: [String: QuotaAccountSettings]

    private static let settingsKey = "quotaAccountSettings"
    private var refreshTimer: Timer?
    private var countdownTimer: Timer?

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.settingsKey)
        settings = saved.flatMap { try? JSONDecoder().decode([String: QuotaAccountSettings].self, from: $0) } ?? [:]
    }

    func start() {
        guard refreshTimer == nil else { return }
        now = .now
        refreshAutomatically()
        refreshTimer = scheduleTimer(interval: 300, tolerance: 5) { $0.refreshAutomatically() }
        countdownTimer = scheduleTimer(interval: 60, tolerance: 2) { $0.now = .now }
    }

    func stop() {
        refreshTimer?.invalidate()
        countdownTimer?.invalidate()
        refreshTimer = nil
        countdownTimer = nil
    }

    private func scheduleTimer(interval: TimeInterval, tolerance: TimeInterval,
                               action: @escaping @MainActor (QuotaStore) -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                if let self, self.refreshTimer != nil { action(self) }
            }
        }
        timer.tolerance = tolerance
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    func status(for account: QuotaAccount) -> QuotaStatus { statuses[account] ?? QuotaStatus() }

    func name(for account: QuotaAccount, in language: PanelLanguage) -> String {
        customName(for: account) ?? language.text(account.defaultName)
    }

    func customName(for account: QuotaAccount) -> String? {
        let name = settings(for: account).name
        return name.isEmpty || name == account.defaultName ? nil : name
    }

    func settings(for account: QuotaAccount) -> QuotaAccountSettings {
        settings[account.rawValue] ?? QuotaAccountSettings()
    }

    func key(for account: QuotaAccount) throws -> String {
        if account.acceptsKey { return try QuotaKeys.read(account) ?? "" }
        return ""
    }

    func save(_ account: QuotaAccount, settings draft: QuotaAccountSettings, key: String, originalKey: String) throws {
        let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSource = draft.source.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedIdentity = draft.sshIdentity?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let sshIdentity = trimmedIdentity.isEmpty ? nil : trimmedIdentity
        let sshProxy = try QuotaSources.validatedSSHProxy(draft.sshProxy)
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if account == .codexSSH, !trimmedSource.isEmpty,
           trimmedSource.range(of: #"^(?:[A-Za-z0-9_][A-Za-z0-9_.-]*@)?[A-Za-z0-9][A-Za-z0-9_.-]*$"#,
                               options: .regularExpression) == nil {
            throw QuotaReadError("请输入 SSH 地址，例如 apple@100.97.111.51。")
        }
        if account == .codexLocal, !trimmedSource.isEmpty,
           !NSString(string: trimmedSource).expandingTildeInPath.hasPrefix("/") {
            throw QuotaReadError("请输入 CODEX_HOME 的绝对路径。")
        }
        if let sshIdentity, !NSString(string: sshIdentity).expandingTildeInPath.hasPrefix("/") {
            throw QuotaReadError("请输入 SSH 私钥的绝对路径。")
        }
        let keyChanged = account.acceptsKey && trimmedKey != originalKey
        let saved = settings(for: account)
        let sourceChanged = trimmedSource != saved.source || sshIdentity != saved.sshIdentity || sshProxy != saved.sshProxy
        var updated = settings
        updated[account.rawValue] = QuotaAccountSettings(name: trimmedName, source: trimmedSource,
                                                        sshIdentity: sshIdentity, sshProxy: sshProxy)
        let encoded = try JSONEncoder().encode(updated)
        if keyChanged {
            guard trimmedKey.utf8.allSatisfy({ (33...126).contains($0) }) else {
                throw QuotaReadError("请粘贴 API Key，去掉其中的空格或换行。")
            }
            try QuotaKeys.write(trimmedKey, for: account)
        }
        UserDefaults.standard.set(encoded, forKey: Self.settingsKey)
        settings = updated
        if keyChanged || sourceChanged {
            statuses[account] = nil
        }
        if QuotaAccount.automaticRefreshAccounts.contains(account) { refresh(account) }
    }

    private func refreshAutomatically() {
        for account in QuotaAccount.automaticRefreshAccounts { refresh(account) }
    }

    func refreshAll() {
        for account in QuotaAccount.allCases { refresh(account) }
    }

    func refresh(_ account: QuotaAccount) {
        var status = status(for: account)
        guard !status.isRefreshing else { return }
        let request = UUID()
        status.request = request
        status.error = nil
        statuses[account] = status

        let setting = settings(for: account)
        let source = setting.source.isEmpty ? account.defaultSource : setting.source
        Task { [weak self] in
            guard let self else { return }
            let value: QuotaValue
            do {
                switch account {
                case .codexLocal:
                    let path = NSString(string: source).expandingTildeInPath
                    let quota = try await QuotaSources.codex(home: path)
                    value = .codex(quota, fetchedAt: .now)
                case .codexSSH:
                    let quota = try await QuotaSources.codex(sshTarget: source, sshIdentity: setting.sshIdentity,
                                                             sshProxy: setting.sshProxy)
                    value = .codex(quota, fetchedAt: .now)
                case .miniMax:
                    let quota = try await QuotaSources.miniMax(key: QuotaKeys.read(account))
                    value = .miniMax(quota, fetchedAt: .now)
                case .deepSeek1, .deepSeek2, .deepSeek3:
                    guard let key = try QuotaKeys.read(account) else {
                        throw QuotaReadError("请在设置中粘贴 API Key。")
                    }
                    value = .deepSeek(try await QuotaSources.deepSeek(key: key))
                }
            } catch {
                guard statuses[account]?.request == request else { return }
                statuses[account]?.request = nil
                statuses[account]?.error = (error as? QuotaReadError)?.message ?? PanelMessage("读取失败，请检查连接后重试。")
                return
            }

            guard statuses[account]?.request == request else { return }
            statuses[account] = QuotaStatus(value: value)
            now = .now
        }
    }
}

private enum QuotaKeys {
    static func read(_ account: QuotaAccount) throws -> String? {
        var query = attributes(for: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = result as? Data, let key = String(data: data, encoding: .utf8) else {
            throw QuotaReadError("无法读取钥匙串中的 API Key。")
        }
        return key
    }

    static func write(_ key: String, for account: QuotaAccount) throws {
        let query = attributes(for: account)
        if key.isEmpty {
            let status = SecItemDelete(query as CFDictionary)
            if status != errSecItemNotFound { try check(status) }
            return
        }

        let data = [kSecValueData as String: Data(key.utf8)]
        let status = SecItemUpdate(query as CFDictionary, data as CFDictionary)
        if status == errSecItemNotFound {
            let item = query.merging(data) { _, new in new }
            try check(SecItemAdd(item as CFDictionary, nil))
        } else {
            try check(status)
        }
    }

    private static func attributes(for account: QuotaAccount) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "shylockwolf.myPanel") + ".quota",
         kSecAttrAccount as String: account.rawValue]
    }

    private static func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else {
            throw QuotaReadError(PanelMessage("无法访问 macOS 钥匙串（%@）。", String(status)))
        }
    }
}
