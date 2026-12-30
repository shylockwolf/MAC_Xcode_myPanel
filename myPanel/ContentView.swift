import SwiftUI
import UniformTypeIdentifiers
import Combine

#if canImport(os)
import os
#endif

#if canImport(os)
private let logSubsystem = "com.noone.MAC_Xcode_myPanel"
private let logCategory = "App"
private let logger = OSLog(subsystem: logSubsystem, category: logCategory)
private func logInfo(_ msg: String) { os_log("%@", log: logger, type: .info, msg) }
private func logDebug(_ msg: String) { os_log("%@", log: logger, type: .debug, msg) }
private func logError(_ msg: String) { os_log("%@", log: logger, type: .error, msg) }
#else
private func logInfo(_ msg: String) { print("INFO: \(msg)") }
private func logDebug(_ msg: String) { print("DEBUG: \(msg)") }
private func logError(_ msg: String) { print("ERROR: \(msg)") }
#endif

private enum PanelMode: String {
    case programs, quotas
}

struct ContentView: View {
    @Binding var language: PanelLanguage

    private static let defaultItemCount = 9
    private static let maxColumns = 4
    static let compactWidth: CGFloat = 500
    static let defaultHeight: CGFloat = 690
    private static let appIcon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)

    @State private var selectedFiles: [String] = Array(repeating: "", count: defaultItemCount * maxColumns)
    @State private var prefs = Preferences(theme: "default", language: "en")
    @State private var itemCount = defaultItemCount
    @State private var isLargePanel = false
    @State private var externalDrives: [URL] = []
    @State private var isEjecting = false
    @State private var ejectingDrive: URL?
    @AppStorage("panelMode") private var panelMode = PanelMode.programs
    @StateObject private var ejectionWindowController = EjectionProgressWindowController()
    @StateObject private var quotaStore = QuotaStore()

    private var maxColumns: Int { Self.maxColumns }
    private var totalItems: Int { itemCount * maxColumns }

    // 单列显示每一行的第一个槽位，四列配置始终保存在同一份数组中。
    private var displayIndices: [Int] {
        isLargePanel ? Array(0..<totalItems) : (0..<itemCount).map { $0 * maxColumns }
    }

    private var assignedCount: Int {
        displayIndices.count { !selectedFiles[$0].isEmpty }
    }

    private var driveOperationInProgress: Bool { isEjecting || ejectingDrive != nil }

    var body: some View {
        VStack(spacing: 0) {
            panelPicker
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) { languageButton.padding(.trailing, 22) }
                .padding(.top, 29)
                .padding(.bottom, 12)

            hero
                .padding(.horizontal, 22)
                .padding(.bottom, 20)

            if panelMode == .programs {
                shortcutsHeader
                    .padding(.horizontal, 22)
                    .padding(.bottom, 12)

                shortcutGrid

                driveShelf
                    .padding(.horizontal, 22)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
            } else {
                QuotaDashboard(store: quotaStore)
            }
        }
        .frame(minWidth: panelMode == .quotas ? 440 : 380, maxWidth: .infinity, minHeight: 360, maxHeight: .infinity)
        .background { PanelBackdrop() }
        .overlay(alignment: .topTrailing) {
            if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                Text("v\(version)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(PanelColors.muted)
                    .padding(.top, 15)
                    .padding(.trailing, 23)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
            }
        }
        .background { PanelWindowReader(preferredWidth: panelMode == .programs && isLargePanel ? 1120 : Self.compactWidth) }
        .preferredColorScheme(.light)
        .onAppear {
            loadConfig()
            refreshExternalDrives()
        }
        .onChange(of: language) { _, language in
            ejectionWindowController.updateLanguage(language)
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in
            refreshExternalDrives()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in
            refreshExternalDrives()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didRenameVolumeNotification)) { _ in
            refreshExternalDrives()
        }
    }

    private var panelPicker: some View {
        Picker(language.text("面板"), selection: $panelMode) {
            Text(language.text("程序")).tag(PanelMode.programs)
            Text(language.text("额度")).tag(PanelMode.quotas)
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .fixedSize()
    }

    private var languageButton: some View {
        Button { language = language.other } label: {
            Label(language.other.name, systemImage: "globe")
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 8)
                .frame(height: 25)
                .contentShape(Rectangle())
        }
        .buttonStyle(PanelControlStyle(color: PanelColors.blue))
        .background(PanelColors.surface, in: RoundedRectangle(cornerRadius: 7))
        .accessibilityLabel(language.text("切换为%@", language.other.name))
        .help(language.text("切换为%@", language.other.name))
    }

    private var hero: some View {
        HStack(spacing: 13) {
            Image(nsImage: Self.appIcon)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 66, height: 66)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("myPanel")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .tracking(-1.9)
                    .foregroundStyle(PanelColors.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(language.text(panelMode == .programs ? "文件与应用启动台" : "订阅额度与 API 余额"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PanelColors.muted)
            }
            .lineLimit(1)

            Spacer(minLength: 6)

            if panelMode == .programs {
                capacity
            } else {
                PanelIconButton(symbol: "arrow.clockwise", title: language.text("刷新全部额度"), action: quotaStore.refreshAll)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var capacity: some View {
        let total = displayIndices.count
        let assigned = assignedCount
        return VStack(alignment: .leading, spacing: 5) {
            Text(language.text("快捷位占用"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PanelColors.muted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(assigned.formatted())
                    .font(.system(size: 21, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PanelColors.ink)
                Text("/ \(total)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(PanelColors.muted)
            }
            .lineLimit(1)

            GeometryReader { proxy in
                Capsule()
                    .fill(PanelColors.line)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(LinearGradient(colors: [PanelColors.blue, PanelColors.accent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: proxy.size.width * CGFloat(assigned) / CGFloat(total))
                    }
            }
            .frame(height: 3)
            .accessibilityHidden(true)
        }
        .frame(width: 84)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(PanelColors.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(PanelColors.line) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("快捷位占用"))
        .accessibilityValue(language.text("已使用 %@ 个，共 %@ 个", String(assigned), String(total)))
    }

    private var shortcutsHeader: some View {
        HStack(spacing: 8) {
            Text(language.text("快捷入口"))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(PanelColors.ink)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 4)

            Text(language.text("行数"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PanelColors.muted)
                .accessibilityHidden(true)

            rowStepper
            layoutPicker
        }
        .lineLimit(1)
    }

    private var rowStepper: some View {
        HStack(spacing: 1) {
            PanelIconButton(symbol: "minus", title: language.text("减少一行"), size: 25) { updateItemCount(itemCount - 1) }
                .disabled(itemCount <= 1)
            Text(itemCount.formatted())
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(PanelColors.ink)
                .frame(minWidth: 19)
                .accessibilityLabel(language.text("行数：%@", String(itemCount)))
            PanelIconButton(symbol: "plus", title: language.text("增加一行"), size: 25) { updateItemCount(itemCount + 1) }
                .disabled(itemCount >= 50)
        }
        .padding(3)
        .background(PanelColors.surface, in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(PanelColors.line) }
    }

    private var layoutPicker: some View {
        HStack(spacing: 2) {
            PanelIconButton(symbol: "rectangle.grid.1x2", title: language.text("单列布局"), color: isLargePanel ? PanelColors.muted : PanelColors.accent, selected: !isLargePanel, size: 27) {
                updateLayout(isLarge: false)
            }
            .accessibilityAddTraits(isLargePanel ? [] : .isSelected)
            PanelIconButton(symbol: "square.grid.2x2", title: language.text("大面板布局"), color: isLargePanel ? PanelColors.accent : PanelColors.muted, selected: isLargePanel, size: 27) {
                updateLayout(isLarge: true)
            }
            .accessibilityAddTraits(isLargePanel ? .isSelected : [])
        }
        .padding(2)
        .background(PanelColors.surface, in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(PanelColors.line) }
    }

    private var shortcutGrid: some View {
        GeometryReader { geometry in
            let columnCount = isLargePanel ? (geometry.size.width >= 840 ? maxColumns : 2) : 1
            let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: columnCount)
            ScrollView {
                LazyVGrid(columns: columns, spacing: 9) {
                    ForEach(displayIndices, id: \.self) { index in
                        PanelShortcutTile(
                            path: selectedFiles[index],
                            position: slotNumber(for: index),
                            action: { handleButtonClick(index: index) },
                            clear: { clearItem(index: index) }
                        )
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 2)
            }
        }
    }

    private var driveShelf: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                PanelIcon(symbol: "externaldrive", size: 34)

                VStack(alignment: .leading, spacing: 3) {
                    Text(language.text("外接磁盘"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PanelColors.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(driveStatus)
                        .font(.system(size: 11))
                        .foregroundStyle(PanelColors.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                if driveOperationInProgress {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel(language.text("正在弹出磁盘"))
                }
                PanelIconButton(symbol: "arrow.clockwise", title: language.text("刷新外接磁盘"), action: refreshExternalDrives)
                Button(action: ejectAllDrives) {
                    Label(language.text("全部弹出"), systemImage: "eject")
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PanelControlStyle(color: PanelColors.accent, selected: !externalDrives.isEmpty))
                .disabled(externalDrives.isEmpty || driveOperationInProgress)
            }

            if !externalDrives.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 7) {
                        ForEach(externalDrives, id: \.self) { drive in
                            driveButton(for: drive)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 14)
                .fill(PanelColors.surface)
                .shadow(color: PanelColors.ink.opacity(0.075), radius: 7, x: 0, y: 3)
        }
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(PanelColors.line) }
    }

    private var driveStatus: String {
        if driveOperationInProgress { return language.text("正在弹出磁盘…") }
        if externalDrives.isEmpty { return language.text("未连接外接磁盘") }
        return language.text("已连接 %@ 个磁盘", String(externalDrives.count))
    }

    private func driveButton(for drive: URL) -> some View {
        Button { ejectDrive(drive) } label: {
            HStack(spacing: 6) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: drive.path))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 16, height: 16)
                    .accessibilityHidden(true)
                Text(drive.lastPathComponent)
                    .lineLimit(1)
                Image(systemName: "eject")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(PanelColors.accent)
                    .accessibilityHidden(true)
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 8)
            .frame(height: 26)
            .frame(maxWidth: 215)
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelControlStyle(color: PanelColors.ink))
        .background(PanelColors.raised, in: RoundedRectangle(cornerRadius: 7))
        .accessibilityLabel(language.text("弹出 %@", drive.lastPathComponent))
        .help(language.text("弹出 %@", drive.lastPathComponent))
        .disabled(driveOperationInProgress)
    }

    private func slotNumber(for index: Int) -> Int {
        (isLargePanel ? index : index / maxColumns) + 1
    }

    private func updateLayout(isLarge: Bool) {
        guard isLarge != isLargePanel else { return }
        isLargePanel = isLarge
        saveConfig()
    }

    private func handleButtonClick(index: Int) {
        if selectedFiles[index].isEmpty {
            selectFile(index: index)
        } else {
            openFile(index: index)
        }
    }
    
    private func clearItem(index: Int) {
        selectedFiles[index] = ""
        saveConfig()
    }
    
    private func selectFile(index: Int) {
        let panel = NSOpenPanel()
        panel.title = language.text("为第 %@ 个快捷位选择文件", String(slotNumber(for: index)))
        panel.prompt = language.text("选择")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.item]
        if panel.runModal() == .OK {
            if let url = panel.url {
                logInfo("用户选择了文件: \(url.path)")
                let isFile = FileManager.default.fileExists(atPath: url.path)
                let isAppBundle = url.pathExtension == "app" && FileManager.default.fileExists(atPath: url.path)
                logDebug("文件存在: \(isFile), 是应用包: \(isAppBundle)")
                if isFile || isAppBundle {
                    selectedFiles[index] = url.path
                    saveConfig()
                    logInfo("成功选择文件 \(index + 1): \(url.path)")
                } else {
                    logError("错误: 选择的路径不是有效的文件或应用")
                }
            }
        }
    }
    
    private func openFile(index: Int) {
        let filePath = selectedFiles[index]
        guard !filePath.isEmpty else {
            showAlert(title: language.text("警告"), message: language.text("未选择文件"))
            return
        }
        let fileURL = URL(fileURLWithPath: filePath)
        let isFile = FileManager.default.fileExists(atPath: filePath)
        let isAppBundle = fileURL.pathExtension == "app" && FileManager.default.fileExists(atPath: filePath)
        guard isFile || isAppBundle else {
            showAlert(title: language.text("警告"), message: language.text("打开失败"))
            return
        }
        if isAppBundle {
            let config = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.openApplication(at: fileURL, configuration: config) { (app, error) in
                if let error = error {
                    showAlert(title: language.text("警告"), message: language.text("打开失败：%@", error.localizedDescription))
                    logError("打开失败: \(error.localizedDescription)")
                } else {
                    logInfo("已打开 \(index + 1): \(filePath)")
                }
            }
        } else {
            if NSWorkspace.shared.open(fileURL) {
                logInfo("已打开 \(index + 1): \(filePath)")
            } else {
                showAlert(title: language.text("警告"), message: language.text("打开失败"))
                logError("打开失败: 无法打开文件")
            }
        }
    }
    
    private func saveConfig() {
        var lastModifiedTimes: [TimeInterval] = []
        for filePath in selectedFiles {
            if !filePath.isEmpty {
                do {
                    let attrs = try FileManager.default.attributesOfItem(atPath: filePath)
                    if let mod = attrs[.modificationDate] as? Date {
                        lastModifiedTimes.append(mod.timeIntervalSince1970)
                    } else {
                        lastModifiedTimes.append(0)
                    }
                } catch {
                    logError("获取文件修改时间失败: \(filePath), 错误: \(error.localizedDescription)")
                    lastModifiedTimes.append(0)
                }
            } else {
                lastModifiedTimes.append(0)
            }
        }
        let cfg = AppConfig(lastOpenedFiles: selectedFiles, preferences: prefs, lastModifiedTimes: lastModifiedTimes, itemCount: itemCount, isLargePanel: isLargePanel)
        ConfigManager.shared.saveConfig(cfg)
    }
    
    private func loadConfig() {
        guard let config = ConfigManager.shared.loadConfig() else { return }

        itemCount = min(max(config.itemCount, 1), 50)
        isLargePanel = config.isLargePanel
        prefs = config.preferences

        if config.lastOpenedFiles.count == totalItems {
            selectedFiles = config.lastOpenedFiles
        } else {
            // 旧配置只按顺序保存单列项目，把它们放回每行的第一个槽位。
            selectedFiles = Array(repeating: "", count: totalItems)
            for (row, path) in config.lastOpenedFiles.prefix(itemCount).enumerated() {
                selectedFiles[row * maxColumns] = path
            }
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: language.text("确定"))
        alert.runModal()
    }
    
    private func updateItemCount(_ newCount: Int) {
        guard (1...50).contains(newCount), newCount != itemCount else { return }
        itemCount = newCount
        let missing = totalItems - selectedFiles.count
        if missing > 0 {
            selectedFiles.append(contentsOf: Array(repeating: "", count: missing))
        } else if missing < 0 {
            selectedFiles.removeLast(-missing)
        }
        saveConfig()
    }

    private func refreshExternalDrives() {
        var drives: [URL] = []
        
        // 获取所有挂载的卷
        guard let mountedVolumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) else {
            logError("无法获取挂载卷列表")
            externalDrives = []
            return
        }
        
        logInfo("检测到 \(mountedVolumes.count) 个挂载卷")
        
        for volumeURL in mountedVolumes {
            let path = volumeURL.path
            // 解析符号链接获取真实路径
            let resolvedPath = volumeURL.resolvingSymlinksInPath().path
            
            logInfo("检查卷: \(path), 解析后: \(resolvedPath)")
            
            // 检查是否是外接设备
            // 1. 路径以 /Volumes/ 开头（符号链接路径）
            // 2. 或解析后的路径以 /Volumes/ 开头
            // 3. 排除根目录
            let isExternal = (path.hasPrefix("/Volumes/") || resolvedPath.hasPrefix("/Volumes/")) 
                             && path != "/" 
                             && resolvedPath != "/"
            
            if isExternal {
                drives.append(volumeURL)
                logInfo("添加外接设备: \(volumeURL.lastPathComponent)")
            }
        }
        
        externalDrives = drives
        logInfo("共检测到 \(drives.count) 个外接设备")
    }
    
    private func ejectDrive(_ driveURL: URL) {
        guard !driveOperationInProgress else { return }
        ejectingDrive = driveURL
        Task {
            defer { ejectingDrive = nil }
            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: driveURL)
                logInfo("已弹出设备: \(driveURL.path)")
                await MainActor.run {
                    self.refreshExternalDrives()
                }
            } catch {
                // 检查是否是 OSStatus error -35 (nsvErr - No Such Volume)
                // 这个错误表示卷已经不存在，意味着磁盘已经弹出或被卸载
                let nsError = error as NSError
                if nsError.domain == "NSOSStatusErrorDomain" && nsError.code == -35 {
                    logInfo("磁盘已经顺利弹出: \(driveURL.path)")
                    await MainActor.run {
                        self.refreshExternalDrives()
                    }
                    return // 视为成功，不显示错误
                }
                
                logError("弹出设备失败（初始）: \(error.localizedDescription)")
                
                // 每2秒检查一次，最多检查5次（共10秒）
                var ejected = false
                for attempt in 1...5 {
                    try? await Task.sleep(nanoseconds: 2_000_000_000) // 等待 2 秒
                    logInfo("检查磁盘状态（第\(attempt)次，共5次）: \(driveURL.path)")
                    
                    await MainActor.run {
                        self.refreshExternalDrives()
                    }
                    
                    // 检查磁盘是否还在
                    if !self.externalDrives.contains(driveURL) {
                        ejected = true
                        logInfo("磁盘实际已成功弹出: \(driveURL.path)")
                        break
                    }
                }
                
                // 如果10秒后磁盘还在，显示错误
                if !ejected {
                    await MainActor.run {
                        logError("磁盘弹出超时（10秒）: \(driveURL.path)")
                        self.showAlert(title: language.text("弹出失败"),
                                       message: language.text("磁盘弹出超时（等待 10 秒）：%@", driveURL.lastPathComponent))
                    }
                }
            }
        }
    }
    
    private func ejectAllDrives() {
        guard !externalDrives.isEmpty, !driveOperationInProgress else { return }
        isEjecting = true
        var logs = [PanelMessage("开始弹出所有外接设备…")]
        ejectionWindowController.updateLogs(logs)
        ejectionWindowController.showWindow(language: language)
        
        Task {
            let drivesToEject = externalDrives
            var failedDrives: [(URL, String)] = []
            
            for driveURL in drivesToEject {
                logs.append(PanelMessage("正在弹出：%@", driveURL.lastPathComponent))
                await MainActor.run {
                    ejectionWindowController.updateLogs(logs)
                }
                
                do {
                    try NSWorkspace.shared.unmountAndEjectDevice(at: driveURL)
                    logInfo("已弹出设备: \(driveURL.path)")
                    logs.append(PanelMessage("✓ 成功弹出：%@", driveURL.lastPathComponent))
                    await MainActor.run {
                        ejectionWindowController.updateLogs(logs)
                    }
                } catch {
                    let nsError = error as NSError
                    if nsError.domain == "NSOSStatusErrorDomain" && nsError.code == -35 {
                        logInfo("磁盘已经顺利弹出: \(driveURL.path)")
                        logs.append(PanelMessage("✓ 磁盘已经顺利弹出：%@", driveURL.lastPathComponent))
                        await MainActor.run {
                            ejectionWindowController.updateLogs(logs)
                        }
                        continue
                    }
                    
                    logError("弹出设备失败（初始）: \(driveURL.path) - \(error.localizedDescription)")
                    // 不在窗口显示，只记录到失败列表
                    failedDrives.append((driveURL, error.localizedDescription))
                }
            }
            
            var stillFailed: [(URL, String)] = failedDrives
            
            if !stillFailed.isEmpty {
                for attempt in 1...5 {
                    if stillFailed.isEmpty {
                        break
                    }
                    
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    logInfo("批量检查磁盘状态（第\(attempt)次，共5次）")
                    
                    await MainActor.run {
                        self.refreshExternalDrives()
                    }
                    
                    var newStillFailed: [(URL, String)] = []
                    for (driveURL, errorMsg) in stillFailed {
                        if self.externalDrives.contains(driveURL) {
                            newStillFailed.append((driveURL, errorMsg))
                        } else {
                            logInfo("磁盘实际已成功弹出: \(driveURL.path)")
                            logs.append(PanelMessage("✓ 成功弹出：%@", driveURL.lastPathComponent))
                            await MainActor.run {
                                ejectionWindowController.updateLogs(logs)
                            }
                        }
                    }
                    stillFailed = newStillFailed
                }
            }
            
            await MainActor.run {
                let succeeded = stillFailed.isEmpty
                for (driveURL, _) in stillFailed {
                    logError("磁盘弹出超时（10秒）: \(driveURL.path)")
                    logs.append(PanelMessage("✗ 弹出失败：%@", driveURL.lastPathComponent))
                }
                self.refreshExternalDrives()
                ejectionWindowController.updateLogs(logs, finished: true, succeeded: succeeded)

                if !succeeded {
                    let messages = stillFailed.map { $0.0.lastPathComponent }.joined(separator: "\n")
                    self.showAlert(title: language.text("部分磁盘弹出失败"), message: messages)
                }

                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    self.ejectionWindowController.closeWindow()
                    self.isEjecting = false
                }
            }
        }
    }
}

class EjectionProgressWindowController: ObservableObject {
    private var window: NSPanel?
    private var logs: [PanelMessage] = []

    func showWindow(language: PanelLanguage) {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 410, height: 270),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = language.text("弹出外接磁盘")
        panel.appearance = NSAppearance(named: .aqua)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.contentView = NSHostingView(rootView: EjectionProgressView(logs: logs))
        window = panel
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    func updateLanguage(_ language: PanelLanguage) {
        window?.title = language.text("弹出外接磁盘")
    }

    func updateLogs(_ newLogs: [PanelMessage], finished: Bool = false, succeeded: Bool = false) {
        logs = newLogs
        if let hostingView = window?.contentView as? NSHostingView<EjectionProgressView> {
            hostingView.rootView = EjectionProgressView(logs: newLogs, finished: finished, succeeded: succeeded)
        }
    }

    func closeWindow() {
        window?.close()
        window = nil
    }
}

private struct EjectionProgressView: View {
    @AppStorage(PanelLanguage.preferenceKey) private var language = PanelLanguage.chinese
    let logs: [PanelMessage]
    var finished = false
    var succeeded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                PanelIcon(symbol: "eject", size: 36)
                Text(status)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(PanelColors.ink)
                Spacer()
                if !finished {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityHidden(true)
                }
            }

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(logs.indices, id: \.self) { index in
                            Text(logs[index].text(in: language))
                                .font(.system(size: 12))
                                .foregroundStyle(logColor(logs[index].key))
                                .id(index)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
                .onChange(of: logs.count) { _, count in
                    if count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
                }
            }
            .background(PanelColors.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(PanelColors.line) }
        }
        .padding(16)
        .frame(width: 410, height: 270)
        .background { PanelBackdrop() }
    }

    private var status: String {
        if !finished { return language.text("正在弹出磁盘") }
        return language.text(succeeded ? "所有磁盘已弹出" : "部分磁盘弹出失败")
    }

    private func logColor(_ log: String) -> Color {
        if log.hasPrefix("✓") { return PanelColors.accent }
        if log.hasPrefix("✗") { return PanelColors.danger }
        return PanelColors.muted
    }
}
