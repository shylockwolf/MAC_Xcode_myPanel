import Darwin
import Dispatch
import Foundation

nonisolated struct CodexRateWindow: Decodable, Sendable {
    let usedPercent: Int
    let windowDurationMins: Int?
    let resetsAt: TimeInterval?

    var remainingPercent: Int { 100 - min(max(usedPercent, 0), 100) }
    var resetDate: Date? { resetsAt.map(Date.init(timeIntervalSince1970:)) }
}

nonisolated struct CodexQuota: Decodable, Sendable {
    let primary: CodexRateWindow?
    let secondary: CodexRateWindow?
}

nonisolated struct DeepSeekBalance: Decodable, Sendable {
    let currency: String
    let totalBalance: String

    private enum CodingKeys: String, CodingKey {
        case currency
        case totalBalance = "total_balance"
    }
}

nonisolated struct QuotaReadError: LocalizedError {
    let message: PanelMessage
    var errorDescription: String? { message.text(in: .chinese) }

    init(_ key: String) { message = PanelMessage(key) }
    init(_ message: PanelMessage) { self.message = message }
}

nonisolated enum QuotaSources {
    private struct RPCResponse<Result: Decodable>: Decodable {
        let id: Int
        let result: Result?
    }

    private struct CodexAccount: Decodable {
        struct Account: Decodable { let type: String }
        let account: Account?
    }

    private struct CodexLimits: Decodable {
        let rateLimits: CodexQuota
        let rateLimitsByLimitId: [String: CodexQuota]?
    }

    private struct DeepSeekResponse: Decodable {
        let balanceInfos: [DeepSeekBalance]

        enum CodingKeys: String, CodingKey { case balanceInfos = "balance_infos" }
    }

    static func validatedSSHProxy(_ value: String?) throws -> String? {
        guard let address = value?.trimmingCharacters(in: .whitespacesAndNewlines), !address.isEmpty else { return nil }
        // This value is passed to a remote shell. Only allow an HTTP(S) proxy host and port.
        guard address.range(of: #"\Ahttps?://[A-Za-z0-9.\[\]:-]+:[0-9]+\z"#, options: .regularExpression) != nil,
              let url = URLComponents(string: address), let host = url.host, !host.isEmpty,
              let port = url.port, (1...65535).contains(port) else {
            throw QuotaReadError("请输入远端 HTTP 代理地址，例如 http://127.0.0.1:7890。")
        }
        return address
    }

    static func codex(home: String? = nil, sshTarget: String? = nil, sshIdentity: String? = nil,
                      sshProxy: String? = nil) async throws -> CodexQuota {
        try await runCLI {
            var environment = CLIProcess.environment()
            for key in ["OPENAI_API_KEY", "CODEX_API_KEY", "CODEX_PERSONAL_ACCESS_TOKEN"] {
                environment.removeValue(forKey: key)
            }
            let cli: CLIProcess
            let initializationError: String
            if let sshTarget {
                let setup = #"export PATH="$PATH:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$HOME/.workbuddy/binaries/node/current/bin:/Applications/ChatGPT.app/Contents/Resources/codex-cli/codex-path"; unset OPENAI_API_KEY CODEX_API_KEY CODEX_PERSONAL_ACCESS_TOKEN; "#
                let command: String
                if let proxy = try validatedSSHProxy(sshProxy) {
                    let variables = ["HTTP_PROXY", "HTTPS_PROXY", "http_proxy", "https_proxy"].map { "\($0)='\(proxy)'" }
                    command = setup + "export \(variables.joined(separator: " ")); exec codex --disable respect_system_proxy app-server"
                } else {
                    command = setup + "exec codex app-server"
                }
                var arguments = [
                    "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=5", "-o", "ForwardAgent=no",
                    "-o", "ClearAllForwardings=yes"
                ]
                if let sshIdentity {
                    let path = NSString(string: sshIdentity).expandingTildeInPath
                    guard FileManager.default.isReadableFile(atPath: path) else {
                        throw QuotaReadError("无法读取所选 SSH 私钥，请检查路径。")
                    }
                    arguments += ["-o", "IdentitiesOnly=yes", "-i", path]
                }
                cli = try CLIProcess("/usr/bin/ssh", arguments: arguments + ["--", sshTarget, command],
                                     environment: environment, interactive: true)
                initializationError = "无法连接 SSH 或启动远端 Codex，请检查地址和免密登录。"
            } else {
                if let home {
                    var isDirectory: ObjCBool = false
                    guard FileManager.default.fileExists(atPath: home, isDirectory: &isDirectory), isDirectory.boolValue else {
                        throw QuotaReadError("找不到登录目录，请在设置中选择已登录的 CODEX_HOME。")
                    }
                    environment["CODEX_HOME"] = home
                }
                cli = try CLIProcess("codex", arguments: ["app-server"], environment: environment, interactive: true)
                initializationError = "无法初始化 Codex，请检查本机 CLI 版本和配置。"
            }
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
            try cli.send(["id": 0, "method": "initialize", "params": [
                "clientInfo": ["name": "my_panel", "title": "myPanel", "version": version]
            ]])
            let _: EmptyResponse = try readReply(cli, id: 0, error: initializationError)
            try cli.send(["method": "initialized"])
            try cli.send(["id": 1, "method": "account/read", "params": ["refreshToken": false]])
            let accountError = sshTarget == nil ? "无法读取 Codex 登录状态。" : "无法读取远端 Codex 登录状态，请检查远端网络或代理。"
            let account: CodexAccount = try readReply(cli, id: 1, error: accountError)
            guard account.account?.type == "chatgpt" else {
                throw QuotaReadError(sshTarget == nil ? "请在本机用 ChatGPT 账号运行 codex login。" : "请在远端用 ChatGPT 账号运行 codex login。")
            }

            try cli.send(["id": 2, "method": "account/rateLimits/read"])
            let result: CodexLimits = try readReply(cli, id: 2, error: "无法读取订阅额度，请检查登录状态和网络。")
            let quota = result.rateLimitsByLimitId?["codex"] ?? result.rateLimits
            guard quota.primary != nil || quota.secondary != nil else {
                throw QuotaReadError("该 Codex 账号暂无订阅额度数据。")
            }
            return quota
        }
    }

    static func miniMax(key: String?) async throws -> MMXQuotaResponse {
        try await runCLI {
            var environment = CLIProcess.environment()
            let temporaryConfig = try key.map(makeMiniMaxConfig)
            defer {
                if let temporaryConfig { try? FileManager.default.removeItem(at: temporaryConfig) }
            }
            if let temporaryConfig {
                environment["MMX_CONFIG_DIR"] = temporaryConfig.path
                environment.removeValue(forKey: "MINIMAX_API_KEY")
                environment.removeValue(forKey: "MINIMAX_BASE_URL")
                environment.removeValue(forKey: "MINIMAX_VERBOSE")
            }

            let cli = try CLIProcess("mmx", arguments: [
                "quota", "show", "--output", "json", "--non-interactive", "--no-color", "--timeout", "15"
            ], environment: environment)
            let output = try cli.readAll()
            let status = try cli.exitStatus()
            switch status {
            case 0: break
            case 3: throw QuotaReadError("请运行 mmx auth login，或在设置中填写有效的 Token Plan Key。")
            case 5: throw QuotaReadError("MiniMax 读取超时，请重试。")
            default: throw QuotaReadError(PanelMessage("mmx quota 执行失败（退出码 %@）。", String(status)))
            }
            guard let quota = try? JSONDecoder().decode(MMXQuotaResponse.self, from: output),
                  quota.models.contains(where: { $0.name.lowercased() != "video" }) else {
                throw QuotaReadError("MiniMax 未返回订阅额度，请检查 Token Plan 和地区。")
            }
            return quota
        }
    }

    static func deepSeek(key: String, session: URLSession = .shared) async throws -> [DeepSeekBalance] {
        var request = URLRequest(url: URL(string: "https://api.deepseek.com/user/balance")!,
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode else {
            throw QuotaReadError("DeepSeek 返回了无效的响应。")
        }
        switch status {
        case 200: break
        case 401, 403: throw QuotaReadError("DeepSeek API Key 无效或已失效。")
        default: throw QuotaReadError(PanelMessage("DeepSeek 查询失败（HTTP %@）。", String(status)))
        }
        guard let balances = try? JSONDecoder().decode(DeepSeekResponse.self, from: data).balanceInfos,
              !balances.isEmpty else {
            throw QuotaReadError("DeepSeek 未返回余额。")
        }
        return balances
    }

    private struct EmptyResponse: Decodable {}

    private static func readReply<Result: Decodable>(_ cli: CLIProcess, id: Int, error: String) throws -> Result {
        let decoder = JSONDecoder()
        while let line = try cli.readLine() {
            guard let reply = try? decoder.decode(RPCResponse<Result>.self, from: line), reply.id == id else { continue }
            guard let result = reply.result else { throw QuotaReadError(error) }
            return result
        }
        throw QuotaReadError(error)
    }

    private static func makeMiniMaxConfig(key: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("myPanel-mmx-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        do {
            // This CLI version prioritizes OAuth over environment keys. Use a separate local config for overrides.
            let data = try JSONSerialization.data(withJSONObject: ["api_key": key])
            let file = directory.appendingPathComponent("config.json")
            guard FileManager.default.createFile(atPath: file.path, contents: data,
                                                 attributes: [.posixPermissions: 0o600]) else {
                throw QuotaReadError("无法为 MiniMax 准备临时配置。")
            }
            return directory
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    private static func runCLI<Output: Sendable>(_ operation: @escaping @Sendable () throws -> Output) async throws -> Output {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result(catching: operation))
            }
        }
    }
}

// Codex uses a long-lived JSONL stream, so reads must be bounded even while stdout stays open.
nonisolated private final class CLIProcess {
    private let process = Process()
    private let output = Pipe()
    private let input: Pipe?
    private let finished = DispatchSemaphore(value: 0)
    private let deadline = DispatchTime.now() + .seconds(20)
    private var pending = Data()
    private var bytesRead = 0
    private var reachedEOF = false

    init(_ command: String, arguments: [String], environment: [String: String], interactive: Bool = false) throws {
        input = interactive ? Pipe() : nil
        let directories = (environment["PATH"] ?? "").split(separator: ":")
        let candidates = command.hasPrefix("/") ? [command] : directories.map { "\($0)/\(command)" }
        guard let executable = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw QuotaReadError(PanelMessage("找不到 %@ CLI，请检查本机安装。", command))
        }
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = input.map { $0 as Any } ?? FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [finished] _ in finished.signal() }
        if let input { _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) }
        do {
            try process.run()
        } catch {
            throw QuotaReadError(PanelMessage("无法启动 %@ CLI，请检查本机安装。", command))
        }
    }

    deinit {
        try? input?.fileHandleForWriting.close()
        if process.isRunning, finished.wait(timeout: .now() + .milliseconds(200)) == .timedOut {
            process.terminate()
        }
    }

    static func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if environment["HOME"] == nil { environment["HOME"] = home }
        var paths = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        paths += [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
                  home + "/.workbuddy/binaries/node/current/bin", "/Applications/ChatGPT.app/Contents/Resources/codex-cli/codex-path"]
        for root in [".workbuddy/binaries/node/versions", ".nvm/versions/node", ".local/share/mise/installs/node"] {
            let directory = home + "/" + root
            let versions = (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []
            paths += versions.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
                .map { directory + "/" + $0 + "/bin" }
        }
        environment["PATH"] = paths.filter { $0.hasPrefix("/") }.joined(separator: ":")
        return environment
    }

    func send(_ message: [String: Any]) throws {
        var line = try JSONSerialization.data(withJSONObject: message)
        line.append(10)
        try input?.fileHandleForWriting.write(contentsOf: line)
    }

    func readLine() throws -> Data? {
        while !reachedEOF || !pending.isEmpty {
            if let newline = pending.firstIndex(of: 10) {
                let line = Data(pending[..<newline])
                pending.removeSubrange(...newline)
                return line
            }
            if reachedEOF {
                defer { pending.removeAll() }
                return pending
            }
            pending.append(try readChunk())
        }
        return nil
    }

    func readAll() throws -> Data {
        var result = Data()
        while !reachedEOF { result.append(try readChunk()) }
        return result
    }

    func exitStatus() throws -> Int32 {
        guard finished.wait(timeout: deadline) == .success else { throw QuotaReadError("CLI 读取超时，请重试。") }
        return process.terminationStatus
    }

    private func readChunk() throws -> Data {
        let fd = output.fileHandleForReading.fileDescriptor
        var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        var buffer = [UInt8](repeating: 0, count: 8192)
        while DispatchTime.now() < deadline {
            let remaining = deadline.uptimeNanoseconds - min(deadline.uptimeNanoseconds, DispatchTime.now().uptimeNanoseconds)
            let ready = poll(&descriptor, 1, Int32((remaining + 999_999) / 1_000_000))
            if ready == 0 { break }
            if ready == -1, errno == EINTR { continue }
            guard ready > 0 else { throw QuotaReadError("无法读取 CLI 输出。") }
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count == -1, errno == EINTR { continue }
            guard count >= 0 else { throw QuotaReadError("无法读取 CLI 输出。") }
            bytesRead += count
            guard bytesRead <= 2_000_000 else { throw QuotaReadError("CLI 返回的数据过大。") }
            reachedEOF = count == 0
            return Data(buffer.prefix(count))
        }
        throw QuotaReadError("CLI 读取超时，请重试。")
    }
}
