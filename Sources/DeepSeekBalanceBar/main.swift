import AppKit
import Foundation

private enum Constants {
    static let apiKeyDefaultsKey = "DeepSeekAPIKey"
    static let showWaveformDefaultsKey = "ShowConsumptionWaveform"
    static let defaultRefreshInterval: TimeInterval = 60
    static let maxWaveformSamples = 60
    static let balanceURL = URL(string: "https://api.deepseek.com/user/balance")!
}

private struct BalanceResponse: Decodable, Sendable {
    let isAvailable: Bool
    let balanceInfos: [BalanceInfo]

    enum CodingKeys: String, CodingKey {
        case isAvailable = "is_available"
        case balanceInfos = "balance_infos"
    }
}

private struct BalanceInfo: Decodable, Sendable {
    let currency: String
    let totalBalance: String
    let grantedBalance: String
    let toppedUpBalance: String

    enum CodingKeys: String, CodingKey {
        case currency
        case totalBalance = "total_balance"
        case grantedBalance = "granted_balance"
        case toppedUpBalance = "topped_up_balance"
    }
}

private final class APIKeyStore {
    func readAPIKey() -> String? {
        UserDefaults.standard.string(forKey: Constants.apiKeyDefaultsKey)
    }

    func saveAPIKey(_ key: String) {
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(trimmedKey, forKey: Constants.apiKeyDefaultsKey)
    }

    func deleteAPIKey() {
        UserDefaults.standard.removeObject(forKey: Constants.apiKeyDefaultsKey)
    }
}

private struct DeepSeekClient: Sendable {
    func fetchBalance(apiKey: String) async throws -> BalanceResponse {
        var request = URLRequest(url: Constants.balanceURL)
        request.httpMethod = "GET"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ClientError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw ClientError.httpStatus(httpResponse.statusCode, data)
        }

        return try JSONDecoder().decode(BalanceResponse.self, from: data)
    }
}

private enum ClientError: LocalizedError {
    case invalidResponse
    case httpStatus(Int, Data)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "DeepSeek 返回了无效响应"
        case let .httpStatus(code, data):
            let body = String(data: data, encoding: .utf8) ?? ""
            return "DeepSeek 请求失败：HTTP \(code)\(body.isEmpty ? "" : "，\(body)")"
        }
    }
}

@MainActor
private final class DeepSeekBalanceBarApp: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let apiKeyStore = APIKeyStore()
    private let client = DeepSeekClient()
    private var timer: Timer?
    private var latestBalance: BalanceResponse?
    private var latestError: String?
    private var isRefreshing = false
    private var previousDisplayedBalance: Decimal?
    private var consumptionSamples = Array(repeating: 0.0, count: Constants.maxWaveformSamples)
    private var showsWaveform: Bool {
        get {
            if UserDefaults.standard.object(forKey: Constants.showWaveformDefaultsKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: Constants.showWaveformDefaultsKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Constants.showWaveformDefaultsKey)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installEditMenu()
        statusItem.button?.image = makeMeasuringCupIcon()
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.toolTip = "DeepSeek API 余额"
        updateStatusTitle("DS--")
        buildMenu()
        refreshBalance()
        timer = Timer.scheduledTimer(withTimeInterval: Constants.defaultRefreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshBalance()
            }
        }
    }

    private func installEditMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let editMenuItem = NSMenuItem()

        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q"))
        appMenuItem.submenu = appMenu

        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(NSMenuItem(title: "撤销", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: "重做", action: Selector(("redo:")), keyEquivalent: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editMenuItem.submenu = editMenu

        mainMenu.addItem(appMenuItem)
        mainMenu.addItem(editMenuItem)
        NSApp.mainMenu = mainMenu
    }

    private func buildMenu() {
        let menu = NSMenu()

        if let latestBalance {
            let availabilityTitle = latestBalance.isAvailable ? "可用" : "不可用"
            let availabilityItem = NSMenuItem(title: availabilityTitle, action: nil, keyEquivalent: "")
            availabilityItem.isEnabled = false
            menu.addItem(availabilityItem)

            for info in latestBalance.balanceInfos {
                let total = NSMenuItem(
                    title: "\(info.currency) \(compactAmount(info.totalBalance))",
                    action: nil,
                    keyEquivalent: ""
                )
                total.isEnabled = false
                menu.addItem(total)

                let detail = NSMenuItem(
                    title: "赠 \(compactAmount(info.grantedBalance))  充 \(compactAmount(info.toppedUpBalance))",
                    action: nil,
                    keyEquivalent: ""
                )
                detail.isEnabled = false
                menu.addItem(detail)
            }
        } else if let latestError {
            let errorItem = NSMenuItem(title: latestError, action: nil, keyEquivalent: "")
            errorItem.isEnabled = false
            menu.addItem(errorItem)
        } else {
            let placeholder = NSMenuItem(title: "未刷新", action: nil, keyEquivalent: "")
            placeholder.isEnabled = false
            menu.addItem(placeholder)
        }

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "刷新", action: #selector(refreshBalanceMenuAction), keyEquivalent: "r"))
        let waveformItem = NSMenuItem(title: "余额波形", action: #selector(toggleWaveform), keyEquivalent: "w")
        waveformItem.state = showsWaveform ? .on : .off
        menu.addItem(waveformItem)
        menu.addItem(NSMenuItem(title: "API Key...", action: #selector(showAPIKeyPrompt), keyEquivalent: ","))

        if apiKeyStore.readAPIKey() != nil {
            menu.addItem(NSMenuItem(title: "清除 Key", action: #selector(clearAPIKey), keyEquivalent: ""))
        }

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    @objc private func refreshBalanceMenuAction() {
        refreshBalance()
    }

    @objc private func toggleWaveform() {
        showsWaveform.toggle()
        if let latestBalance {
            updateStatusTitle(title(for: latestBalance))
        }
        buildMenu()
    }

    private func refreshBalance() {
        guard !isRefreshing else { return }
        guard let apiKey = apiKeyStore.readAPIKey(), !apiKey.isEmpty else {
            latestBalance = nil
            latestError = "请先设置 DeepSeek API Key"
            updateStatusTitle("DS?", showsWaveform: false)
            buildMenu()
            return
        }

        isRefreshing = true
        updateStatusTitle("DS...", showsWaveform: false)
        buildMenu()

        Task {
            do {
                let balance = try await client.fetchBalance(apiKey: apiKey)
                await MainActor.run {
                    self.latestBalance = balance
                    self.latestError = nil
                    self.recordConsumptionSample(from: balance)
                    self.updateStatusTitle(self.title(for: balance))
                    self.isRefreshing = false
                    self.buildMenu()
                }
            } catch {
                await MainActor.run {
                    self.latestBalance = nil
                    self.latestError = error.localizedDescription
                    self.updateStatusTitle("DS!", showsWaveform: false)
                    self.isRefreshing = false
                    self.buildMenu()
                }
            }
        }
    }

    private func title(for balance: BalanceResponse) -> String {
        guard let preferredInfo = balance.balanceInfos.first(where: { $0.currency == "CNY" }) ?? balance.balanceInfos.first else {
            return balance.isAvailable ? "DSOK" : "DS0"
        }

        let symbol = preferredInfo.currency == "CNY" ? "¥" : "$"
        return "\(symbol)\(compactAmount(preferredInfo.totalBalance))"
    }

    private func recordConsumptionSample(from balance: BalanceResponse) {
        guard let currentBalance = displayedBalanceDecimal(from: balance) else { return }
        let consumption: Double
        if let previousDisplayedBalance, previousDisplayedBalance > currentBalance {
            let delta = NSDecimalNumber(decimal: previousDisplayedBalance - currentBalance)
            consumption = max(0, delta.doubleValue)
        } else {
            consumption = 0
        }

        previousDisplayedBalance = currentBalance
        consumptionSamples.append(consumption)
        if consumptionSamples.count > Constants.maxWaveformSamples {
            consumptionSamples.removeFirst(consumptionSamples.count - Constants.maxWaveformSamples)
        }
    }

    private func displayedBalanceDecimal(from balance: BalanceResponse) -> Decimal? {
        let preferredInfo = balance.balanceInfos.first(where: { $0.currency == "CNY" }) ?? balance.balanceInfos.first
        guard let rawBalance = preferredInfo?.totalBalance else { return nil }
        return Decimal(string: rawBalance)
    }

    private func updateStatusTitle(_ title: String, showsWaveform shouldShowWaveform: Bool? = nil) {
        guard let button = statusItem.button else { return }
        let shouldShowWaveform = shouldShowWaveform ?? showsWaveform

        guard shouldShowWaveform else {
            button.title = title
            return
        }

        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
            .foregroundColor: NSColor.labelColor
        ]
        let attributedTitle = NSMutableAttributedString(string: "\(title) ", attributes: titleAttributes)
        let attachment = NSTextAttachment()
        attachment.image = makeWaveformIcon(samples: consumptionSamples)
        attachment.bounds = NSRect(x: 0, y: -2, width: 34, height: 12)
        attributedTitle.append(NSAttributedString(attachment: attachment))
        button.attributedTitle = attributedTitle
    }

    private func makeMeasuringCupIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18))
        image.lockFocus()

        NSColor.labelColor.setStroke()

        let cup = NSBezierPath()
        cup.lineWidth = 1.7
        cup.lineCapStyle = .round
        cup.lineJoinStyle = .round
        cup.move(to: NSPoint(x: 5, y: 15))
        cup.line(to: NSPoint(x: 13, y: 15))
        cup.line(to: NSPoint(x: 12, y: 4))
        cup.curve(
            to: NSPoint(x: 6, y: 4),
            controlPoint1: NSPoint(x: 11.2, y: 3),
            controlPoint2: NSPoint(x: 6.8, y: 3)
        )
        cup.close()
        cup.stroke()

        let handle = NSBezierPath()
        handle.lineWidth = 1.5
        handle.lineCapStyle = .round
        handle.lineJoinStyle = .round
        handle.move(to: NSPoint(x: 13, y: 12.5))
        handle.curve(
            to: NSPoint(x: 13, y: 7.5),
            controlPoint1: NSPoint(x: 16.4, y: 12.3),
            controlPoint2: NSPoint(x: 16.4, y: 7.7)
        )
        handle.stroke()

        for y in [12.0, 9.5, 7.0] {
            let mark = NSBezierPath()
            mark.lineWidth = 1.2
            mark.lineCapStyle = .round
            mark.move(to: NSPoint(x: 6.7, y: y))
            mark.line(to: NSPoint(x: y == 9.5 ? 10.3 : 9.1, y: y))
            mark.stroke()
        }

        image.unlockFocus()
        image.isTemplate = true
        return image
    }

    private func makeWaveformIcon(samples: [Double]) -> NSImage {
        let image = NSImage(size: NSSize(width: 34, height: 12))
        image.lockFocus()

        let bounds = NSRect(x: 0, y: 0, width: 34, height: 12)
        NSColor.clear.setFill()
        bounds.fill()

        let normalizedSamples = samples.isEmpty ? [0] : samples
        let maxSample = max(normalizedSamples.max() ?? 0, 0.000_001)
        let path = NSBezierPath()
        path.lineWidth = 1.4
        path.lineCapStyle = .round
        path.lineJoinStyle = .round

        for (index, sample) in normalizedSamples.enumerated() {
            let x: CGFloat
            if normalizedSamples.count == 1 {
                x = 0
            } else {
                x = CGFloat(index) / CGFloat(normalizedSamples.count - 1) * bounds.width
            }
            let intensity = CGFloat(sample / maxSample)
            let y = 2 + intensity * 8

            if index == 0 {
                path.move(to: NSPoint(x: x, y: y))
            } else {
                path.line(to: NSPoint(x: x, y: y))
            }
        }

        NSColor.labelColor.setStroke()
        path.stroke()

        image.unlockFocus()
        image.isTemplate = true
        return image
    }

    private func compactAmount(_ rawValue: String) -> String {
        guard let value = Decimal(string: rawValue) else {
            return rawValue
        }

        let number = NSDecimalNumber(decimal: value)
        let formatter = NumberFormatter()
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = false
        return formatter.string(from: number) ?? rawValue
    }

    @objc private func showAPIKeyPrompt() {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = "DeepSeek API Key"
        alert.informativeText = "保存在本机应用设置中。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 22))
        input.placeholderString = "sk-..."
        input.stringValue = apiKeyStore.readAPIKey() ?? ""
        alert.accessoryView = input

        DispatchQueue.main.async {
            input.window?.makeFirstResponder(input)
            input.currentEditor()?.selectAll(nil)
        }

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }

        apiKeyStore.saveAPIKey(input.stringValue)
        latestError = nil
        refreshBalance()
    }

    @objc private func clearAPIKey() {
        apiKeyStore.deleteAPIKey()
        latestBalance = nil
        latestError = "请先设置 DeepSeek API Key"
        updateStatusTitle("DS?", showsWaveform: false)
        buildMenu()
    }

    private func showError(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "DeepSeekBalanceBar 出错了"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
private let delegate = DeepSeekBalanceBarApp()
app.delegate = delegate
app.run()
