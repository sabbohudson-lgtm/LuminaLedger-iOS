import Foundation
import SwiftUI
import UserNotifications

struct ToastBannerItem: Equatable, Identifiable {
    let id = UUID()
    let message: String
    let isError: Bool
    let durationSec: Double
}

final class HeynoteNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge, .list])
    }
}

@MainActor
final class AppStore: ObservableObject {
    @Published var isLoggedIn: Bool = false
    @Published var currentUser: UserProfile? = nil
    @Published var savedAccounts: [SavedAccount] = []
    @Published var isAuthLoading: Bool = false
    @Published var authError: String? = nil

    @Published var ledgers: [LedgerBook] = []
    @Published var activeLedgerId: String = ""
    @Published var friendsState: FriendsState = FriendsState()
    @Published var snapshot: LedgerSnapshot = LedgerSnapshot()

    @Published var selectedMonth: String = LuminaFormat.currentYm()
    @Published var themeStyle: AppThemeStyle = .lavenderWhite
    @Published var hideAmounts: Bool = false
    @Published var hapticEnabled: Bool = true
    @Published var autoReimburseMemoEnabled: Bool = true
    @Published var customBgPath: String? = nil
    @Published var customBgVeilAlpha: Double = 0.72
    @Published var assetCategories: [String] = PreferencesManager.defaultAssetCategories
    @Published var savingsLocations: [String] = PreferencesManager.defaultSavingsLocations
    @Published var goodItemChannels: [String] = PreferencesManager.defaultGoodItemChannels
    @Published var goodItemCategories: [String] = PreferencesManager.defaultGoodItemCategories
    @Published var dailyReminder: DailyReminderConfig = DailyReminderConfig()
    @Published var moduleReminderConfig: AppModuleReminderConfig = AppModuleReminderConfig()
    @Published var customReminders: [CustomDateReminder] = []
    @Published var appHubLayout: AppHubLayoutConfig = AppHubLayoutConfig()

    @Published var isSyncing: Bool = false
    @Published var banner: ToastBannerItem? = nil
    @Published var recycleBinItems: [RecycleBinEntry] = []
    @Published var savingsMilestoneEvent: SavingsMilestoneEvent? = nil

    private let prefs = PreferencesManager.shared
    private let db = LocalSQLiteStore.shared
    private let api = CloudflareAPIClient.shared
    private let notifDelegate = HeynoteNotificationDelegate()
    private var toastTask: Task<Void, Never>? = nil
    private var pendingAutoSync: Bool = false
    private var pendingForceFullPull: Bool = false
    private var authSessionGeneration: Int = 0
    private let currentSyncSchemaVersion: Int = 8

    var activeLedger: LedgerBook? {
        ledgers.first(where: { $0.id == activeLedgerId }) ?? ledgers.first
    }

    var memberDisplayNameMap: [String: String] {
        var map: [String: String] = [:]
        for m in activeLedger?.members ?? [] {
            map[m.userId] = m.displayName.isEmpty ? m.username : m.displayName
        }
        return map
    }

    init() {
        UNUserNotificationCenter.current().delegate = notifDelegate
        themeStyle = AppThemeStyle.from(prefs.themeStyleRaw)
        hideAmounts = prefs.hideAmounts
        hapticEnabled = prefs.hapticEnabled
        autoReimburseMemoEnabled = prefs.autoReimburseMemoEnabled
        customBgPath = prefs.customBgPath
        customBgVeilAlpha = prefs.customBgVeilAlpha
        assetCategories = prefs.assetCategories
        savingsLocations = prefs.savingsLocations
        goodItemChannels = prefs.goodItemChannels
        goodItemCategories = prefs.goodItemCategories
        dailyReminder = prefs.dailyReminder
        moduleReminderConfig = prefs.moduleReminderConfig
        customReminders = prefs.customReminders
        appHubLayout = prefs.appHubLayoutConfig
        savedAccounts = prefs.savedAccounts

        let token = prefs.authToken
        if !token.isEmpty, let user = prefs.savedUser {
            isLoggedIn = true
            currentUser = user
            ledgers = db.loadLedgers()
            activeLedgerId = resolveActiveLedgerId(preferred: prefs.activeLedgerId, list: ledgers)
            reloadSnapshot()
            processDueAutoRecurringBills()
            Task { await syncNow(forceFullPull: false, silent: true) }
            Task { await refreshFriends() }
        }
    }

    private func resolveActiveLedgerId(preferred: String, list: [LedgerBook]) -> String {
        if !preferred.isEmpty, list.contains(where: { $0.id == preferred }) { return preferred }
        return list.first?.id ?? ""
    }

    func reloadSnapshot() {
        snapshot = db.loadSnapshot(activeLedgerId: activeLedgerId)
        recycleBinItems = db.loadRecentDeletedEntries(retentionDays: 30)
        syncAllLocalReminders()
        pushWidgetSnapshot()
    }

    func pushWidgetSnapshot() {
        let curYm = LuminaFormat.currentYm()
        let isAllTime = activeLedger?.isAllTimeDisplay == true
        let scopedTxs = isAllTime
            ? snapshot.transactions.filter { !$0.excluded }
            : snapshot.transactions.filter { !$0.excluded && LuminaFormat.ym(fromMs: $0.occurredAt) == curYm }
        let exp = scopedTxs.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
        let inc = scopedTxs.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
        let totalBudget = isAllTime ? 0 : (snapshot.budgets.first(where: { $0.yearMonth == curYm && $0.categoryId == nil })?.limitCents ?? 0)
        let remaining = totalBudget > 0 ? (totalBudget - exp) : 0
        let ratio = totalBudget > 0 ? max(0.0, min(1.0, Double(remaining) / Double(totalBudget))) : 1.0

        let nearestAnn = snapshot.anniversaries
            .map { ($0, LunarCalendarHelper.computeCountdown(for: $0)) }
            .filter { $0.1.daysUntil >= 0 }
            .min { $0.1.daysUntil < $1.1.daysUntil }
        let pendingReimburse = snapshot.transactions.filter { $0.reimbursable && !$0.isReimbursed }.count

        WidgetSharedBridge.writeSnapshot(
            WidgetSharedSnapshot(
                ledgerName: activeLedger?.name ?? "默认账本",
                themeStyleRaw: themeStyle.rawValue,
                monthLabel: isAllTime ? "全部汇总" : LuminaFormat.ymDisplay(curYm),
                monthExpenseCents: exp,
                monthIncomeCents: inc,
                monthBudgetLimitCents: totalBudget,
                budgetRemainingCents: remaining,
                budgetRatio: ratio,
                nearestAnniversaryTitle: nearestAnn?.0.title,
                nearestAnniversaryDays: nearestAnn?.1.daysUntil,
                pendingReimburseCount: pendingReimburse,
                updatedAtMs: Date.nowMs
            )
        )
    }

    func showToast(_ message: String, isError: Bool = false, durationSec: Double = 0.9) {
        toastTask?.cancel()
        let item = ToastBannerItem(message: message, isError: isError, durationSec: durationSec)
        banner = item
        toastTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(durationSec * 1_000_000_000))
            if !Task.isCancelled && banner?.id == item.id {
                banner = nil
            }
        }
    }

    func onAppForeground() {
        guard isLoggedIn else { return }
        reloadSnapshot()
        processDueAutoRecurringBills()
        Task {
            await syncNow(forceFullPull: false, silent: true)
            await refreshFriends()
        }
    }

    // MARK: - Auth

    @discardableResult
    func login(username: String, password: String) async -> Bool {
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUser.isEmpty, !password.isEmpty else {
            authError = "请输入账号和密码"
            return false
        }
        isAuthLoading = true
        authError = nil
        do {
            let res = try await api.login(username: cleanUser, password: password)
            guard res.ok, let token = res.token, let user = res.user else {
                let msg = res.error ?? "登录失败"
                authError = msg
                isAuthLoading = false
                return false
            }
            applyAuthSuccess(token: token, user: user, ledgers: res.ledgers ?? [])
            await syncNow(forceFullPull: true, silent: true)
            await refreshFriends()
            isAuthLoading = false
            return true
        } catch {
            authError = error.localizedDescription
            isAuthLoading = false
            return false
        }
    }

    @discardableResult
    func register(username: String, password: String, displayName: String) async -> Bool {
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUser.isEmpty, password.count >= 6 else {
            authError = "请输入账号且密码至少 6 位"
            return false
        }
        isAuthLoading = true
        authError = nil
        do {
            let res = try await api.register(username: cleanUser, password: password, displayName: displayName)
            guard res.ok, let token = res.token, let user = res.user else {
                authError = res.error ?? "注册失败"
                isAuthLoading = false
                return false
            }
            applyAuthSuccess(token: token, user: user, ledgers: res.ledgers ?? [])
            await syncNow(forceFullPull: true, silent: true)
            isAuthLoading = false
            return true
        } catch {
            authError = error.localizedDescription
            isAuthLoading = false
            return false
        }
    }

    @discardableResult
    func switchToSavedAccount(_ acc: SavedAccount) async -> Bool {
        if acc.userId == currentUser?.id && isLoggedIn {
            return true
        }
        guard !acc.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            let msg = "该账号登录凭证无效，请使用密码重新登录"
            authError = msg
            showToast(msg, isError: true, durationSec: 1.8)
            return false
        }
        isAuthLoading = true
        authError = nil
        do {
            let res = try await api.getMe(token: acc.token)
            guard res.ok, let user = res.user else {
                let msg = res.error ?? "登录状态已过期，请重新输入密码"
                authError = msg
                showToast(msg, isError: true, durationSec: 1.8)
                isAuthLoading = false
                return false
            }
            applyAuthSuccess(token: acc.token, user: user, ledgers: res.ledgers ?? [])
            await syncNow(forceFullPull: true, silent: true)
            await refreshFriends()
            showToast("已切换至 \(user.displayName)")
            isAuthLoading = false
            return true
        } catch {
            authError = error.localizedDescription
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
            isAuthLoading = false
            return false
        }
    }

    func removeSavedAccount(_ userId: String) {
        prefs.removeSavedAccount(userId: userId)
        savedAccounts = prefs.savedAccounts
    }

    private func applyAuthSuccess(token: String, user: UserProfile, ledgers list: [LedgerBook]) {
        authSessionGeneration += 1
        isSyncing = false
        pendingAutoSync = false
        pendingForceFullPull = false
        db.clearAll()
        prefs.saveSession(token: token, user: user)
        prefs.setLastSyncAtMs(0)
        db.replaceLedgers(list)
        savedAccounts = prefs.savedAccounts
        appHubLayout = AppHubLayoutConfig()
        prefs.appHubLayoutConfig = AppHubLayoutConfig()
        selectedMonth = LuminaFormat.currentYm()
        friendsState = FriendsState()
        recycleBinItems = []
        currentUser = user
        isLoggedIn = true
        ledgers = list
        activeLedgerId = resolveActiveLedgerId(preferred: "", list: list)
        prefs.activeLedgerId = activeLedgerId
        reloadSnapshot()
    }

    func logout() {
        authSessionGeneration += 1
        isSyncing = false
        pendingAutoSync = false
        pendingForceFullPull = false
        prefs.clearSession()
        db.clearAll()
        isLoggedIn = false
        currentUser = nil
        ledgers = []
        activeLedgerId = ""
        friendsState = FriendsState()
        snapshot = LedgerSnapshot()
        recycleBinItems = []
        appHubLayout = AppHubLayoutConfig()
        prefs.appHubLayoutConfig = AppHubLayoutConfig()
        savedAccounts = prefs.savedAccounts
    }

    // MARK: - Cloud Sync Engine

    func syncNow(forceFullPull: Bool = false, silent: Bool = true) async {
        let token = prefs.authToken
        let gen = authSessionGeneration
        guard isLoggedIn, !token.isEmpty else { return }
        if isSyncing {
            pendingAutoSync = true
            if forceFullPull { pendingForceFullPull = true }
            return
        }
        isSyncing = true

        do {
            let lastSync = prefs.getLastSyncAtMs()
            let needsSchemaFullPull = prefs.syncSchemaVersion < currentSyncSchemaVersion
            let effectiveFullPull = forceFullPull || needsSchemaFullPull
            let sinceForPull: Int64 = effectiveFullPull ? 0 : lastSync
            // 60-second safety overlap prevents minor device clock skew from skipping freshly saved local changes
            let localSince: Int64 = lastSync > 60_000 ? lastSync - 60_000 : 0
            var localChanges = db.getChangesSince(localSince)
            if appHubLayout.updatedAt > 0 {
                localChanges.appHubConfig = CloudAppHubConfig(
                    userId: currentUser?.id,
                    appHubLayoutJson: appHubLayout.encodedJson(),
                    updatedAt: appHubLayout.updatedAt
                )
            }
            let prevLedgerIds = Set(ledgers.map { $0.id })

            let res = try await api.sync(token: token, lastSyncAt: sinceForPull, changes: localChanges)
            guard gen == authSessionGeneration else { return }
            guard res.ok else {
                if !silent { showToast(res.error ?? "同步失败", isError: true, durationSec: 1.6) }
                isSyncing = false
                return
            }

            if let u = res.user {
                currentUser = u
                prefs.saveSession(token: token, user: u)
                savedAccounts = prefs.savedAccounts
            }
            var hasNewLedger = false
            if let remoteLedgers = res.ledgers, !remoteLedgers.isEmpty {
                hasNewLedger = remoteLedgers.contains { !prevLedgerIds.contains($0.id) }
                db.replaceLedgers(remoteLedgers)
                ledgers = remoteLedgers
                activeLedgerId = resolveActiveLedgerId(preferred: activeLedgerId, list: remoteLedgers)
                prefs.activeLedgerId = activeLedgerId
            }
            if let changes = res.changes {
                db.applyRemoteChanges(changes)
                if let remoteCfg = changes.appHubConfig,
                   remoteCfg.updatedAt >= appHubLayout.updatedAt,
                   var decoded = AppHubLayoutConfig.decode(from: remoteCfg.appHubLayoutJson) {
                    decoded.updatedAt = remoteCfg.updatedAt
                    appHubLayout = decoded
                    prefs.appHubLayoutConfig = decoded
                }
            }

            if hasNewLedger && sinceForPull > 0 {
                let fullRes = try await api.sync(token: token, lastSyncAt: 0, changes: SyncPayload())
                guard gen == authSessionGeneration else { return }
                if let fullChanges = fullRes.changes {
                    db.applyRemoteChanges(fullChanges)
                }
                prefs.setLastSyncAtMs(fullRes.serverTime ?? res.serverTime ?? Date.nowMs)
            } else {
                prefs.setLastSyncAtMs(res.serverTime ?? Date.nowMs)
            }
            if needsSchemaFullPull {
                prefs.syncSchemaVersion = currentSyncSchemaVersion
            }

            reloadSnapshot()
            if !silent { showToast("已同步云端最新数据") }
        } catch {
            guard gen == authSessionGeneration else { return }
            if !silent { showToast(error.localizedDescription, isError: true, durationSec: 1.8) }
        }

        guard gen == authSessionGeneration else { return }
        isSyncing = false
        if pendingAutoSync {
            let nextFull = pendingForceFullPull
            pendingAutoSync = false
            pendingForceFullPull = false
            await syncNow(forceFullPull: nextFull, silent: true)
        }
    }

    private func triggerBackgroundSync() {
        Task { await syncNow(forceFullPull: false, silent: true) }
    }

    // MARK: - Month & Ledger Switching

    func selectMonth(_ ym: String) {
        selectedMonth = ym
    }

    func shiftMonth(_ delta: Int) {
        selectedMonth = LuminaFormat.shiftYm(selectedMonth, byMonths: delta)
    }

    func selectLedger(_ id: String) {
        guard ledgers.contains(where: { $0.id == id }) else { return }
        activeLedgerId = id
        prefs.activeLedgerId = id
        reloadSnapshot()
    }

    // MARK: - Preferences & Appearance

    func toggleHideAmounts() {
        hideAmounts.toggle()
        prefs.hideAmounts = hideAmounts
    }

    func setThemeStyle(_ style: AppThemeStyle) {
        themeStyle = style
        prefs.themeStyleRaw = style.rawValue
        pushWidgetSnapshot()
    }

    func updateAppHubLayout(_ config: AppHubLayoutConfig) {
        var next = config
        next.updatedAt = Date.nowMs
        appHubLayout = next
        prefs.appHubLayoutConfig = next
        triggerBackgroundSync()
    }

    // MARK: - 轻松计数 CRUD（独立于账本切换，云端跨设备同步）

    func saveCountingSession(_ session: CountingSession, silent: Bool = false) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !session.id.isEmpty
        let prev = isEdit ? snapshot.countingSessions.first(where: { $0.id == session.id }) : nil
        let ownerUid = (prev?.userId.isEmpty == false ? prev!.userId : (session.userId.isEmpty ? uid : session.userId))
        let finalRow = CountingSession(
            id: isEdit ? session.id : LuminaFormat.genId("cnt"),
            userId: ownerUid,
            title: session.title.trimmingCharacters(in: .whitespaces).isEmpty ? "轻松计数" : session.title.trimmingCharacters(in: .whitespaces),
            sessionDate: session.sessionDate.isEmpty ? LuminaFormat.todayYmd() : session.sessionDate,
            mode: CountingMode.from(session.mode).rawValue,
            costPerPersonCents: max(0, session.costPerPersonCents),
            status: session.status == "FINISHED" ? "FINISHED" : "ACTIVE",
            participantsJson: session.participantsJson,
            presetsJson: session.presetsJson,
            note: session.note.trimmingCharacters(in: .whitespaces),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .countingSessions, id: finalRow.id, scopeId: ownerUid, updatedAt: now, deletedAt: nil, value: finalRow)
        reloadSnapshot()
        if !silent {
            showToast(isEdit ? "计数场次已更新" : "已新建计数场次")
        }
        triggerBackgroundSync()
    }

    func deleteCountingSession(_ id: String) {
        guard let prev = snapshot.countingSessions.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        var deleted = prev
        deleted.deletedAt = now
        deleted.updatedAt = now
        db.upsert(table: .countingSessions, id: id, scopeId: prev.userId, updatedAt: now, deletedAt: now, value: deleted)
        reloadSnapshot()
        showToast("已删除计数场次")
        triggerBackgroundSync()
    }

    // MARK: - 轻松计数自定义模板 CRUD（多端云同步）

    func saveCountingTemplate(_ tpl: CountingTemplate) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !tpl.id.isEmpty
        let prev = isEdit ? snapshot.countingTemplates.first(where: { $0.id == tpl.id }) : nil
        let finalRow = CountingTemplate(
            id: isEdit ? tpl.id : LuminaFormat.genId("ctpl"),
            userId: uid,
            name: tpl.name.trimmingCharacters(in: .whitespaces).isEmpty ? "自定义模板" : tpl.name.trimmingCharacters(in: .whitespaces),
            mode: CountingMode.from(tpl.mode).rawValue,
            defaultPeople: max(1, min(20, tpl.defaultPeople)),
            costPerPersonCents: max(0, tpl.costPerPersonCents),
            itemsJson: tpl.itemsJson,
            sortOrder: prev?.sortOrder ?? (tpl.sortOrder > 0 ? tpl.sortOrder : snapshot.countingTemplates.count + 1),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .countingTemplates, id: finalRow.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: finalRow)
        reloadSnapshot()
        showToast(isEdit ? "模板已更新并同步云端" : "已新增自定义模板")
        triggerBackgroundSync()
    }

    func deleteCountingTemplate(_ id: String) {
        guard let uid = currentUser?.id,
              let prev = snapshot.countingTemplates.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        var deleted = prev
        deleted.userId = uid
        deleted.deletedAt = now
        deleted.updatedAt = now
        db.upsert(table: .countingTemplates, id: id, scopeId: uid, updatedAt: now, deletedAt: now, value: deleted)
        reloadSnapshot()
        showToast("已删除模板")
        triggerBackgroundSync()
    }

    func resetBuiltInCountingTemplates() {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        for def in CountingTemplate.builtInDefaults {
            var restored = def
            restored.userId = uid
            restored.createdAt = now
            restored.updatedAt = now
            restored.deletedAt = nil
            db.upsert(table: .countingTemplates, id: restored.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: restored)
        }
        reloadSnapshot()
        showToast("已恢复全部内置模板")
        triggerBackgroundSync()
    }

    func setHapticEnabled(_ enabled: Bool) {
        hapticEnabled = enabled
        prefs.hapticEnabled = enabled
    }

    func setAutoReimburseMemoEnabled(_ enabled: Bool) {
        autoReimburseMemoEnabled = enabled
        prefs.autoReimburseMemoEnabled = enabled
    }

    func setCustomBackground(path: String?) {
        customBgPath = path
        prefs.customBgPath = path
        showToast(path == nil ? "已恢复默认主题背景" : "全局自定义背景已生效")
    }

    func setCustomBackgroundVeil(_ alpha: Double) {
        customBgVeilAlpha = alpha
        prefs.customBgVeilAlpha = alpha
    }

    // MARK: - Profile & Image Upload

    func updateProfile(displayName: String, motto: String, avatarUrl: String?) async {
        do {
            let res = try await api.updateProfile(token: prefs.authToken, displayName: displayName, motto: motto, avatarUrl: avatarUrl)
            if let u = res.user {
                currentUser = u
                prefs.saveSession(token: prefs.authToken, user: u)
                savedAccounts = prefs.savedAccounts
                showToast("个人资料已保存")
            }
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func uploadImageBase64(_ base64: String) async throws -> String {
        try await api.uploadImage(token: prefs.authToken, base64: base64)
    }

    // MARK: - Transactions (0.5s Pill Toast + Account Balance Sync + Installments + Reimburse Memo)

    func saveTransaction(
        _ tx: LedgerTransaction,
        installmentCount: Int = 1,
        installmentRepayDay: Int? = nil,
        installmentShortMonthAdvance: Int = 0,
        installmentStartDate: Date? = nil
    ) {
        let now = Date.nowMs
        let isEdit = !tx.id.isEmpty
        let lid = tx.ledgerId.isEmpty ? activeLedgerId : tx.ledgerId
        let trimmedNote = tx.note.trimmingCharacters(in: .whitespaces)
        let catName = tx.categoryId.flatMap { cid in snapshot.categories.first(where: { $0.id == cid })?.name } ?? tx.txType.label

        // Multi-period installment creation with automatic past-period backfill
        if !isEdit && installmentCount > 1 && tx.txType != .transfer {
            let periods = max(2, min(60, installmentCount))
            let startDate = installmentStartDate ?? Date(ms: tx.occurredAt)
            let cal = Calendar.current
            let startComps = cal.dateComponents([.year, .month, .day], from: startDate)
            let startYear = startComps.year ?? cal.component(.year, from: Date())
            let startMonth = startComps.month ?? cal.component(.month, from: Date())
            let repayDay = max(1, min(31, installmentRepayDay ?? (startComps.day ?? 1)))

            let todayComps = cal.dateComponents([.year, .month], from: Date())
            let curYear = todayComps.year ?? startYear
            let curMonth = todayComps.month ?? startMonth
            let monthsElapsed = (curYear - startYear) * 12 + (curMonth - startMonth)
            // Backfill past months + current month (clamped to 1...periods)
            let toGenerate = max(1, min(periods, monthsElapsed + 1))

            let ruleId = LuminaFormat.genId("rec")
            let baseLabel = trimmedNote.isEmpty ? catName : trimmedNote

            // 分期总金额平摊：输入金额为总金额，每期还 总金额 ÷ 期数（余数分计入第 1 期，确保总和 1 分不差）
            let totalCents = tx.amountCents
            let basePerPeriod = max(Int64(1), totalCents / Int64(periods))
            let remainderCents = max(Int64(0), totalCents - basePerPeriod * Int64(periods))
            var lastGeneratedMs = tx.occurredAt
            var latestPeriodTxId: String? = nil

            for idx in 0..<toGenerate {
                let totalM = (startYear * 12 + (startMonth - 1)) + idx
                let y = totalM / 12
                let m = (totalM % 12) + 1
                let d = LuminaFormat.resolveRecurringDayInMonth(
                    year: y,
                    month: m,
                    desiredDay: repayDay,
                    shortMonthAdvanceDays: installmentShortMonthAdvance
                )
                let occDate = LuminaFormat.dateForYmd(year: y, month: m, day: d, hour: 10, minute: 0)
                let occMs = occDate.ms
                lastGeneratedMs = occMs
                let periodCents = basePerPeriod + (idx == 0 ? remainderCents : 0)
                let periodNote = baseLabel.isEmpty
                    ? "分期第 \(idx + 1)/\(periods) 期（总计 \(LuminaFormat.yuan(totalCents))）"
                    : "\(baseLabel) · 分期第 \(idx + 1)/\(periods) 期（总计 \(LuminaFormat.yuan(totalCents))）"
                let newTxId = LuminaFormat.genId("tx")
                if idx == toGenerate - 1 { latestPeriodTxId = newTxId }
                let partTx = LedgerTransaction(
                    id: newTxId,
                    ledgerId: lid,
                    type: tx.type,
                    amountCents: periodCents,
                    feeCents: idx == 0 ? tx.feeCents : 0,
                    categoryId: tx.categoryId,
                    accountId: tx.accountId,
                    targetAccountId: nil,
                    occurredAt: occMs,
                    note: periodNote,
                    recurringRuleId: ruleId,
                    isReimbursable: idx == toGenerate - 1 ? tx.isReimbursable : 0,
                    excludeFromStats: tx.excludeFromStats,
                    createdBy: currentUser?.id,
                    updatedBy: currentUser?.id,
                    createdAt: now + Int64(idx),
                    updatedAt: now + Int64(idx),
                    deletedAt: nil
                )
                db.saveTransactionWithBalance(partTx, previous: nil)
            }

            let nextTotalM = (startYear * 12 + (startMonth - 1)) + toGenerate
            let nextY = nextTotalM / 12
            let nextM = (nextTotalM % 12) + 1
            let nextD = LuminaFormat.resolveRecurringDayInMonth(
                year: nextY,
                month: nextM,
                desiredDay: repayDay,
                shortMonthAdvanceDays: installmentShortMonthAdvance
            )
            let nextRunMs = LuminaFormat.dateForYmd(year: nextY, month: nextM, day: nextD, hour: 9, minute: 0).ms

            let ruleNote = trimmedNote.isEmpty
                ? "总额 \(LuminaFormat.yuan(totalCents)) · 始于 \(String(format: "%04d-%02d", startYear, startMonth))"
                : "总额 \(LuminaFormat.yuan(totalCents)) · 始于 \(String(format: "%04d-%02d", startYear, startMonth)) · \(trimmedNote)"
            let rule = RecurringBill(
                id: ruleId,
                ledgerId: lid,
                title: "\(baseLabel)（\(periods)期分期）",
                type: tx.type,
                amountCents: basePerPeriod,
                categoryId: tx.categoryId,
                accountId: tx.accountId,
                targetAccountId: nil,
                frequency: "INSTALLMENT",
                dayOfPeriod: repayDay,
                shortMonthAdvanceDays: installmentShortMonthAdvance,
                customMonths: "",
                customWeekdays: "",
                endDate: nil,
                nextRunAt: nextRunMs,
                totalInstallments: periods,
                completedInstallments: toGenerate,
                autoPost: 1,
                isActive: toGenerate >= periods ? 0 : 1,
                note: ruleNote,
                createdBy: currentUser?.id,
                createdAt: now,
                updatedAt: now,
                deletedAt: nil
            )
            db.upsert(table: .recurringBills, id: rule.id, scopeId: rule.ledgerId, updatedAt: now, deletedAt: nil, value: rule)

            if tx.reimbursable && autoReimburseMemoEnabled {
                createReimburseMemoIfNeeded(
                    amountCents: basePerPeriod,
                    categoryName: catName,
                    note: "\(baseLabel)（\(periods)期分期，每期 \(LuminaFormat.yuan(basePerPeriod))）",
                    occurredAt: lastGeneratedMs,
                    linkedTxId: latestPeriodTxId
                )
            }

            let txYm = LuminaFormat.ym(fromMs: lastGeneratedMs)
            if txYm != selectedMonth { selectedMonth = txYm }
            reloadSnapshot()
            if toGenerate > 1 {
                showToast("已分期：补录前\(toGenerate - 1)期并记入本期（共\(toGenerate)/\(periods)期）", durationSec: 1.4)
            } else {
                showToast("已创建 \(periods) 期分期并记入第 1 期", durationSec: 1.0)
            }
            triggerBackgroundSync()
            return
        }

        let prev = isEdit ? snapshot.transactions.first(where: { $0.id == tx.id }) : nil
        let finalTx = LedgerTransaction(
            id: isEdit ? tx.id : LuminaFormat.genId("tx"),
            ledgerId: lid,
            type: tx.type,
            amountCents: tx.amountCents,
            feeCents: tx.feeCents,
            categoryId: tx.txType == .transfer ? nil : tx.categoryId,
            accountId: tx.accountId,
            targetAccountId: tx.txType == .transfer ? tx.targetAccountId : nil,
            occurredAt: tx.occurredAt,
            note: trimmedNote,
            recurringRuleId: tx.recurringRuleId ?? prev?.recurringRuleId,
            isReimbursable: tx.isReimbursable,
            excludeFromStats: tx.excludeFromStats,
            createdBy: prev?.createdBy ?? currentUser?.id,
            updatedBy: currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.saveTransactionWithBalance(finalTx, previous: prev)

        // Auto-create "待报销" memo when marked reimbursable
        let newlyReimbursable = finalTx.reimbursable && (!isEdit || prev?.reimbursable != true)
        if newlyReimbursable && autoReimburseMemoEnabled {
            createReimburseMemoIfNeeded(
                amountCents: finalTx.amountCents,
                categoryName: catName,
                note: finalTx.note,
                occurredAt: finalTx.occurredAt,
                linkedTxId: finalTx.id
            )
        }

        let txYm = LuminaFormat.ym(fromMs: finalTx.occurredAt)
        if txYm != selectedMonth {
            selectedMonth = txYm
        }
        reloadSnapshot()
        if finalTx.excluded {
            showToast(isEdit ? "账单已更新（不入账）" : "已记录（不入账）", durationSec: 0.7)
        } else {
            showToast(isEdit ? "账单已更新" : "已记一笔", durationSec: 0.5)
        }
        triggerBackgroundSync()
    }

    private func createReimburseMemoIfNeeded(amountCents: Int64, categoryName: String, note: String, occurredAt: Int64, linkedTxId: String?) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let dateStr = LuminaFormat.dotDateHour(fromMs: occurredAt)
        let amountStr = LuminaFormat.yuan(amountCents)
        let title = "待报销 · \(categoryName) \(amountStr)"
        var lines = [
            "金额：\(amountStr)",
            "分类：\(categoryName)",
            "时间：\(dateStr)"
        ]
        if !note.isEmpty { lines.append("备注：\(note)") }
        let memo = MemoItem(
            id: LuminaFormat.genId("memo"),
            userId: uid,
            title: title,
            content: lines.joined(separator: "\n"),
            tag: "待报销",
            colorHex: "#FFF8EC",
            isPinned: 0,
            reminderAt: nil,
            linkedTxId: linkedTxId,
            createdAt: now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .memos, id: memo.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: memo)
    }

    /// 首页/账单详情确认「已报销」：支持「仅改状态」或「已报销并设为不入账（回滚账户余额）」
    func markTransactionReimbursed(_ txId: String, excludeFromStats: Bool = false) {
        guard var tx = snapshot.transactions.first(where: { $0.id == txId }), !tx.isReimbursed else { return }
        let prev = tx
        let now = Date.nowMs
        tx.isReimbursable = 2
        if excludeFromStats {
            tx.excludeFromStats = 1
        }
        tx.updatedAt = now
        tx.updatedBy = currentUser?.id
        if excludeFromStats && !prev.excluded {
            db.saveTransactionWithBalance(tx, previous: prev)
        } else {
            db.upsert(table: .transactions, id: tx.id, scopeId: tx.ledgerId, updatedAt: now, deletedAt: nil, value: tx)
        }

        let amountStr = LuminaFormat.yuan(tx.amountCents)
        if var memo = snapshot.memos.first(where: { $0.linkedTxId == txId })
            ?? snapshot.memos.first(where: { $0.tag == "待报销" && ($0.title.contains(amountStr) || $0.content.contains(amountStr)) }) {
            memo.tag = "已报销"
            memo.colorHex = "#EAF7F1"
            memo.linkedTxId = txId
            if memo.title.hasPrefix("待报销") {
                memo.title = "已报销" + String(memo.title.dropFirst(3))
            }
            let suffix = excludeFromStats ? " · 已设为不入账" : ""
            let stamp = "报销状态：已完成报销（\(LuminaFormat.dotDateHour(fromMs: now))\(suffix)）"
            if !memo.content.contains("已完成报销") {
                memo.content = memo.content.isEmpty ? stamp : "\(memo.content)\n\(stamp)"
            }
            memo.updatedAt = now
            db.upsert(table: .memos, id: memo.id, scopeId: memo.userId, updatedAt: now, deletedAt: nil, value: memo)
        }
        reloadSnapshot()
        let msg = excludeFromStats ? "已确认报销并设为不入账，对应备忘已归入「已报销」" : "已确认报销，对应备忘已归入「已报销」"
        showToast(msg, durationSec: 1.3)
        triggerBackgroundSync()
    }

    /// 备忘录详情确认「已报销」：支持「仅改状态」或「已报销并设为不入账（回滚关联账单余额）」
    func markMemoReimbursed(_ memoId: String, excludeFromStats: Bool = false) {
        guard var memo = snapshot.memos.first(where: { $0.id == memoId }) else { return }
        let now = Date.nowMs
        memo.tag = "已报销"
        memo.colorHex = "#EAF7F1"
        if memo.title.hasPrefix("待报销") {
            memo.title = "已报销" + String(memo.title.dropFirst(3))
        }
        let suffix = excludeFromStats ? " · 已设为不入账" : ""
        let stamp = "报销状态：已完成报销（\(LuminaFormat.dotDateHour(fromMs: now))\(suffix)）"
        if !memo.content.contains("已完成报销") {
            memo.content = memo.content.isEmpty ? stamp : "\(memo.content)\n\(stamp)"
        }
        memo.updatedAt = now
        db.upsert(table: .memos, id: memo.id, scopeId: memo.userId, updatedAt: now, deletedAt: nil, value: memo)

        let matchedTx: LedgerTransaction? = {
            if let tid = memo.linkedTxId, let t = snapshot.transactions.first(where: { $0.id == tid }) { return t }
            return snapshot.transactions.first(where: { tx in
                tx.reimbursable && (memo.title.contains(LuminaFormat.yuan(tx.amountCents)) || memo.content.contains(LuminaFormat.yuan(tx.amountCents)))
            })
        }()
        if var tx = matchedTx, !tx.isReimbursed {
            let prev = tx
            tx.isReimbursable = 2
            if excludeFromStats {
                tx.excludeFromStats = 1
            }
            tx.updatedAt = now
            tx.updatedBy = currentUser?.id
            if excludeFromStats && !prev.excluded {
                db.saveTransactionWithBalance(tx, previous: prev)
            } else {
                db.upsert(table: .transactions, id: tx.id, scopeId: tx.ledgerId, updatedAt: now, deletedAt: nil, value: tx)
            }
        }
        reloadSnapshot()
        let msg = excludeFromStats ? "已确认报销并设为不入账" : "已完成报销并归类至「已报销」"
        showToast(msg, durationSec: 1.3)
        triggerBackgroundSync()
    }

    func refreshRecycleBin() {
        recycleBinItems = db.loadRecentDeletedEntries(retentionDays: 30)
    }

    func restoreRecycleItem(_ entry: RecycleBinEntry) {
        let ok = db.restoreDeletedEntry(kind: entry.kind, id: entry.id, userId: currentUser?.id)
        if ok {
            reloadSnapshot()
            showToast("已恢复「\(String(entry.title.prefix(14)))」", durationSec: 1.1)
            triggerBackgroundSync()
        } else {
            showToast("恢复失败，记录可能已不存在", isError: true, durationSec: 1.4)
        }
    }

    func clearSavingsMilestone() {
        savingsMilestoneEvent = nil
    }

    func deleteTransaction(_ id: String) {
        guard var target = snapshot.transactions.first(where: { $0.id == id }) else { return }
        let prev = target
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        target.updatedBy = currentUser?.id
        db.saveTransactionWithBalance(target, previous: prev)
        reloadSnapshot()
        showToast("账单已删除", durationSec: 0.7)
        triggerBackgroundSync()
    }

    // MARK: - Categories

    func saveCategory(_ cat: Category) {
        let now = Date.nowMs
        let isEdit = !cat.id.isEmpty
        let prev = isEdit ? snapshot.categories.first(where: { $0.id == cat.id }) : nil
        let finalCat = Category(
            id: isEdit ? cat.id : LuminaFormat.genId("cat"),
            ledgerId: cat.ledgerId.isEmpty ? activeLedgerId : cat.ledgerId,
            name: cat.name.trimmingCharacters(in: .whitespaces),
            kind: cat.kind,
            iconKey: cat.iconKey,
            colorHex: cat.colorHex,
            isSystem: prev?.isSystem ?? 0,
            isEnabled: cat.isEnabled,
            sortOrder: isEdit ? cat.sortOrder : ((snapshot.categories.map { $0.sortOrder }.max() ?? 0) + 1),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .categories, id: finalCat.id, scopeId: finalCat.ledgerId, updatedAt: now, deletedAt: nil, value: finalCat)
        reloadSnapshot()
        showToast(isEdit ? "分类已更新" : "分类已创建")
        triggerBackgroundSync()
    }

    func toggleCategoryEnabled(_ cat: Category, enabled: Bool) {
        var updated = cat
        updated.isEnabled = enabled ? 1 : 0
        updated.updatedAt = Date.nowMs
        db.upsert(table: .categories, id: updated.id, scopeId: updated.ledgerId, updatedAt: updated.updatedAt, deletedAt: nil, value: updated)
        reloadSnapshot()
        triggerBackgroundSync()
    }

    func deleteCategory(_ id: String) {
        guard var cat = snapshot.categories.first(where: { $0.id == id }), !cat.isOtherCategory else { return }
        let now = Date.nowMs
        cat.deletedAt = now
        cat.updatedAt = now
        db.upsert(table: .categories, id: cat.id, scopeId: cat.ledgerId, updatedAt: now, deletedAt: now, value: cat)
        reloadSnapshot()
        showToast("分类已删除")
        triggerBackgroundSync()
    }

    // MARK: - Budgets & Recurring Bills

    func saveBudget(yearMonth: String, categoryId: String?, limitCents: Int64) {
        let now = Date.nowMs
        let existing = snapshot.budgets.first(where: { $0.yearMonth == yearMonth && $0.categoryId == categoryId })
        let row = Budget(
            id: existing?.id ?? LuminaFormat.genId("bud"),
            ledgerId: activeLedgerId,
            yearMonth: yearMonth,
            categoryId: categoryId,
            limitCents: limitCents,
            alertThreshold: existing?.alertThreshold ?? 0.8,
            createdBy: existing?.createdBy ?? currentUser?.id,
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .budgets, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast("预算已保存")
        triggerBackgroundSync()
    }

    func deleteBudget(_ id: String) {
        guard var target = snapshot.budgets.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .budgets, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("预算已删除")
        triggerBackgroundSync()
    }

    func saveRecurringBill(_ bill: RecurringBill) {
        let now = Date.nowMs
        let isEdit = !bill.id.isEmpty
        let prev = isEdit ? snapshot.recurringBills.first(where: { $0.id == bill.id }) : nil
        let computedNext = LuminaFormat.computeNextRecurringRunAt(
            frequency: bill.frequency,
            dayOfPeriod: bill.dayOfPeriod,
            shortMonthAdvanceDays: bill.shortMonthAdvanceDays,
            customMonthsCsv: bill.customMonths,
            customWeekdaysCsv: bill.customWeekdays,
            endDate: bill.endDate,
            afterMs: now,
            includeStartDay: true
        )
        let finalNextRunAt = bill.nextRunAt > 0 ? bill.nextRunAt : computedNext
        let row = RecurringBill(
            id: isEdit ? bill.id : LuminaFormat.genId("rec"),
            ledgerId: activeLedgerId,
            title: bill.title.trimmingCharacters(in: .whitespaces),
            type: bill.type,
            amountCents: bill.amountCents,
            categoryId: bill.categoryId,
            accountId: bill.accountId,
            targetAccountId: bill.targetAccountId,
            frequency: bill.frequency,
            dayOfPeriod: max(1, min(31, bill.dayOfPeriod)),
            shortMonthAdvanceDays: max(0, min(10, bill.shortMonthAdvanceDays)),
            customMonths: bill.customMonths.trimmingCharacters(in: .whitespaces),
            customWeekdays: bill.customWeekdays.trimmingCharacters(in: .whitespaces),
            endDate: bill.endDate?.nilIfBlank,
            nextRunAt: finalNextRunAt,
            totalInstallments: bill.totalInstallments,
            completedInstallments: bill.completedInstallments,
            autoPost: bill.autoPost,
            isActive: bill.isActive,
            note: bill.note.trimmingCharacters(in: .whitespaces),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .recurringBills, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "周期账单已更新" : "周期账单已创建")
        triggerBackgroundSync()
    }

    func executeRecurringBill(_ bill: RecurringBill) {
        if bill.isCompletedInstallment {
            showToast("该分期账单已全部还清", isError: false, durationSec: 1.2)
            return
        }
        if bill.isExpiredByEndDate {
            showToast("该周期账单已超过截止日期", isError: true, durationSec: 1.4)
            return
        }
        let now = Date.nowMs
        let periodLabel = bill.totalInstallments > 0 ? " (第\(bill.completedInstallments + 1)/\(bill.totalInstallments)期)" : ""
        let noteText = (bill.note.isEmpty ? bill.title : "\(bill.title) · \(bill.note)") + periodLabel
        saveTransaction(
            LedgerTransaction(
                id: "",
                ledgerId: activeLedgerId,
                type: bill.type,
                amountCents: bill.amountCents,
                feeCents: 0,
                categoryId: bill.categoryId,
                accountId: bill.accountId,
                targetAccountId: bill.targetAccountId,
                occurredAt: now,
                note: noteText,
                recurringRuleId: bill.id,
                createdBy: currentUser?.id,
                updatedBy: currentUser?.id,
                createdAt: now,
                updatedAt: now,
                deletedAt: nil
            )
        )
        var next = bill
        let baseMs = max(bill.nextRunAt, now)
        let nextMs = LuminaFormat.computeNextRecurringRunAt(
            frequency: bill.frequency,
            dayOfPeriod: bill.dayOfPeriod,
            shortMonthAdvanceDays: bill.shortMonthAdvanceDays,
            customMonthsCsv: bill.customMonths,
            customWeekdaysCsv: bill.customWeekdays,
            endDate: bill.endDate,
            afterMs: baseMs,
            includeStartDay: false
        )
        next.completedInstallments += 1
        next.nextRunAt = nextMs
        if next.isCompletedInstallment {
            next.isActive = 0
        } else if let end = next.endDate?.nilIfBlank, LuminaFormat.ymd(fromMs: nextMs) > end {
            next.isActive = 0
        }
        next.updatedAt = now
        db.upsert(table: .recurringBills, id: next.id, scopeId: next.ledgerId, updatedAt: now, deletedAt: nil, value: next)
        reloadSnapshot()
        triggerBackgroundSync()
    }

    func processDueAutoRecurringBills() {
        guard isLoggedIn, !activeLedgerId.isEmpty else { return }
        let now = Date.nowMs
        let todayYmd = LuminaFormat.todayYmd()
        var postedAny = false

        for bill in snapshot.recurringBills {
            guard bill.isActive == 1, bill.autoPost == 1, !bill.isCompletedInstallment else { continue }
            var current = bill
            var guardCount = 0
            while current.isActive == 1 && !current.isCompletedInstallment && current.nextRunAt <= now && guardCount < 24 {
                let runYmd = LuminaFormat.ymd(fromMs: current.nextRunAt)
                if let end = current.endDate?.nilIfBlank, runYmd > end {
                    current.isActive = 0
                    current.updatedAt = now
                    db.upsert(table: .recurringBills, id: current.id, scopeId: current.ledgerId, updatedAt: now, deletedAt: nil, value: current)
                    postedAny = true
                    break
                }
                let periodLabel = current.totalInstallments > 0 ? " (第\(current.completedInstallments + 1)/\(current.totalInstallments)期)" : ""
                let noteText = (current.note.isEmpty ? current.title : "\(current.title) · \(current.note)") + periodLabel
                let tx = LedgerTransaction(
                    id: LuminaFormat.genId("tx"),
                    ledgerId: current.ledgerId,
                    type: current.type,
                    amountCents: current.amountCents,
                    feeCents: 0,
                    categoryId: current.categoryId,
                    accountId: current.accountId,
                    targetAccountId: current.targetAccountId,
                    occurredAt: current.nextRunAt,
                    note: noteText,
                    recurringRuleId: current.id,
                    createdBy: currentUser?.id,
                    updatedBy: currentUser?.id,
                    createdAt: now + Int64(guardCount),
                    updatedAt: now + Int64(guardCount),
                    deletedAt: nil
                )
                db.saveTransactionWithBalance(tx, previous: nil)
                let nextMs = LuminaFormat.computeNextRecurringRunAt(
                    frequency: current.frequency,
                    dayOfPeriod: current.dayOfPeriod,
                    shortMonthAdvanceDays: current.shortMonthAdvanceDays,
                    customMonthsCsv: current.customMonths,
                    customWeekdaysCsv: current.customWeekdays,
                    endDate: current.endDate,
                    afterMs: current.nextRunAt,
                    includeStartDay: false
                )
                current.completedInstallments += 1
                current.nextRunAt = nextMs
                if current.isCompletedInstallment || (current.endDate?.nilIfBlank != nil && (LuminaFormat.ymd(fromMs: nextMs) > (current.endDate ?? "") || todayYmd > (current.endDate ?? ""))) {
                    current.isActive = 0
                }
                current.updatedAt = now
                db.upsert(table: .recurringBills, id: current.id, scopeId: current.ledgerId, updatedAt: now, deletedAt: nil, value: current)
                postedAny = true
                guardCount += 1
            }
        }
        if postedAny {
            reloadSnapshot()
            triggerBackgroundSync()
        }
    }

    func deleteRecurringBill(_ id: String) {
        guard var target = snapshot.recurringBills.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .recurringBills, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除周期账单")
        triggerBackgroundSync()
    }

    // MARK: - Owned Assets (Independent of Transactions)

    func saveOwnedAsset(_ asset: OwnedAsset, alsoRecordBill: Bool = false, billAccountId: String? = nil, billCategoryId: String? = nil) {
        let now = Date.nowMs
        let isEdit = !asset.id.isEmpty
        let prev = isEdit ? snapshot.ownedAssets.first(where: { $0.id == asset.id }) : nil
        let targetLedgerId = prev?.ledgerId.nilIfBlank ?? asset.ledgerId.nilIfBlank ?? activeLedgerId
        let row = OwnedAsset(
            id: isEdit ? asset.id : LuminaFormat.genId("ast"),
            ledgerId: targetLedgerId,
            ownerTag: asset.ownerTag,
            name: asset.name.trimmingCharacters(in: .whitespaces),
            category: asset.category,
            priceCents: asset.priceCents,
            purchaseDate: asset.purchaseDate,
            expiryDate: asset.expiryDate,
            status: asset.status,
            extrasJson: asset.extrasJson,
            imageBase64: asset.imageBase64,
            note: asset.note.trimmingCharacters(in: .whitespaces),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .ownedAssets, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        if alsoRecordBill && !isEdit && row.priceCents > 0, let accId = billAccountId, !accId.isEmpty {
            saveTransaction(
                LedgerTransaction(
                    id: "",
                    ledgerId: activeLedgerId,
                    type: "EXPENSE",
                    amountCents: row.priceCents,
                    feeCents: 0,
                    categoryId: billCategoryId,
                    accountId: accId,
                    targetAccountId: nil,
                    occurredAt: LuminaFormat.occurredAtMs(forDate: LuminaFormat.date(fromYmd: row.purchaseDate)),
                    note: "购入资产：\(row.name)",
                    recurringRuleId: nil,
                    createdBy: currentUser?.id,
                    updatedBy: currentUser?.id,
                    createdAt: now,
                    updatedAt: now,
                    deletedAt: nil
                )
            )
        } else {
            reloadSnapshot()
            showToast(isEdit ? "资产已更新" : "资产已录入")
            triggerBackgroundSync()
        }
    }

    func deleteOwnedAsset(_ id: String) {
        guard var target = snapshot.ownedAssets.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .ownedAssets, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除资产")
        triggerBackgroundSync()
    }

    func saveAssetCategories(_ list: [String]) {
        prefs.assetCategories = list
        assetCategories = prefs.assetCategories
    }

    // MARK: - Savings Plans & Records

    func saveSavingsPlan(_ plan: SavingsPlan) {
        let now = Date.nowMs
        let isEdit = !plan.id.isEmpty
        let prev = isEdit ? snapshot.savingsPlans.first(where: { $0.id == plan.id }) : nil
        let targetLedgerId = prev?.ledgerId.nilIfBlank ?? plan.ledgerId.nilIfBlank ?? activeLedgerId
        let row = SavingsPlan(
            id: isEdit ? plan.id : LuminaFormat.genId("svp"),
            ledgerId: targetLedgerId,
            name: plan.name.trimmingCharacters(in: .whitespaces),
            targetCents: plan.targetCents,
            defaultLocation: plan.defaultLocation,
            targetDate: plan.targetDate,
            autoDepositEnabled: plan.autoDepositEnabled,
            depositFrequency: plan.depositFrequency,
            depositAmountCents: plan.depositAmountCents,
            depositDayOfPeriod: plan.depositDayOfPeriod,
            nextDepositAt: plan.nextDepositAt,
            colorHex: plan.colorHex,
            iconKey: plan.iconKey,
            note: plan.note.trimmingCharacters(in: .whitespaces),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .savingsPlans, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "存钱计划已更新" : "存钱计划已创建")
        triggerBackgroundSync()
    }

    func deleteSavingsPlan(_ id: String) {
        guard var target = snapshot.savingsPlans.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .savingsPlans, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        for var rec in snapshot.savingsRecords where rec.planId == id {
            rec.deletedAt = now
            rec.updatedAt = now
            db.upsert(table: .savingsRecords, id: rec.id, scopeId: rec.ledgerId, updatedAt: now, deletedAt: now, value: rec)
        }
        reloadSnapshot()
        showToast("存钱计划已删除")
        triggerBackgroundSync()
    }

    func saveSavingsRecord(_ rec: SavingsRecord) {
        let now = Date.nowMs
        let isEdit = !rec.id.isEmpty
        let prev = isEdit ? snapshot.savingsRecords.first(where: { $0.id == rec.id }) : nil
        let targetPlan = snapshot.savingsPlans.first(where: { $0.id == rec.planId })
        let planLedgerId = targetPlan?.ledgerId.nilIfBlank
        let targetLedgerId = prev?.ledgerId.nilIfBlank ?? planLedgerId ?? activeLedgerId

        let beforeCents: Int64 = snapshot.savingsRecords
            .filter { $0.planId == rec.planId }
            .reduce(Int64(0)) { $0 + ($1.type == "DEPOSIT" ? $1.amountCents : -$1.amountCents) }

        let row = SavingsRecord(
            id: isEdit ? rec.id : LuminaFormat.genId("svr"),
            planId: rec.planId,
            ledgerId: targetLedgerId,
            type: rec.type,
            amountCents: rec.amountCents,
            locationName: rec.locationName,
            occurredAt: rec.occurredAt,
            isAuto: rec.isAuto,
            note: rec.note.trimmingCharacters(in: .whitespaces),
            createdBy: prev?.createdBy ?? currentUser?.id,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .savingsRecords, id: row.id, scopeId: row.ledgerId, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()

        // 达成 50% / 100% 里程碑庆祝彩屑与微震动
        if row.type == "DEPOSIT", let plan = targetPlan, plan.targetCents > 0 {
            let afterCents: Int64 = snapshot.savingsRecords
                .filter { $0.planId == rec.planId }
                .reduce(Int64(0)) { $0 + ($1.type == "DEPOSIT" ? $1.amountCents : -$1.amountCents) }
            let beforePct = Double(beforeCents) / Double(plan.targetCents)
            let afterPct = Double(afterCents) / Double(plan.targetCents)
            if beforePct < 1.0 && afterPct >= 1.0 {
                savingsMilestoneEvent = SavingsMilestoneEvent(planName: plan.name, milestonePercent: 100)
            } else if beforePct < 0.5 && afterPct >= 0.5 {
                savingsMilestoneEvent = SavingsMilestoneEvent(planName: plan.name, milestonePercent: 50)
            }
        }

        showToast(row.type == "DEPOSIT" ? "已存入一笔" : "已取出一笔", durationSec: 0.7)
        triggerBackgroundSync()
    }

    func deleteSavingsRecord(_ id: String) {
        guard var target = snapshot.savingsRecords.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .savingsRecords, id: target.id, scopeId: target.ledgerId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("存钱明细已删除")
        triggerBackgroundSync()
    }

    func saveSavingsLocations(_ list: [String]) {
        prefs.savingsLocations = list
        savingsLocations = prefs.savingsLocations
    }

    // MARK: - Anniversaries & Memos

    func saveAnniversary(_ item: AnniversaryItem) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.anniversaries.first(where: { $0.id == item.id }) : nil
        let row = AnniversaryItem(
            id: isEdit ? item.id : LuminaFormat.genId("ann"),
            userId: uid,
            title: item.title.trimmingCharacters(in: .whitespaces),
            category: item.category,
            isLunar: item.isLunar,
            year: item.year,
            month: item.month,
            day: item.day,
            isLeapMonth: item.isLeapMonth,
            repeatYearly: item.repeatYearly,
            isPinned: item.isPinned,
            colorHex: item.colorHex,
            note: item.note.trimmingCharacters(in: .whitespaces),
            reminderAt: item.reminderAt,
            remindDaysBefore: item.remindDaysBefore,
            remindHoursBefore: item.remindHoursBefore,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .anniversaries, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "纪念日已更新" : "已添加纪念日")
        triggerBackgroundSync()
    }

    func deleteAnniversary(_ id: String) {
        guard var target = snapshot.anniversaries.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .anniversaries, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["ann_\(id)"])
        reloadSnapshot()
        showToast("已删除纪念日")
        triggerBackgroundSync()
    }

    func saveMemo(_ item: MemoItem) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.memos.first(where: { $0.id == item.id }) : nil
        let row = MemoItem(
            id: isEdit ? item.id : LuminaFormat.genId("memo"),
            userId: uid,
            title: item.title.trimmingCharacters(in: .whitespaces),
            content: item.content,
            tag: item.tag,
            colorHex: item.colorHex,
            isPinned: item.isPinned,
            reminderAt: item.reminderAt,
            linkedTxId: item.linkedTxId ?? prev?.linkedTxId,
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .memos, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "备忘录已更新" : "备忘录已保存")
        triggerBackgroundSync()
    }

    func deleteMemo(_ id: String) {
        guard var target = snapshot.memos.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .memos, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["memo_\(id)"])
        reloadSnapshot()
        showToast("已删除备忘录")
        triggerBackgroundSync()
    }

    // MARK: - Expiry Items

    func saveExpiryItem(_ item: ExpiryItem) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.expiryItems.first(where: { $0.id == item.id }) : nil
        let row = ExpiryItem(
            id: isEdit ? item.id : LuminaFormat.genId("exp"),
            userId: uid,
            name: item.name.trimmingCharacters(in: .whitespaces),
            itemType: item.itemType,
            category: item.category,
            startDate: item.startDate,
            durationValue: item.durationValue,
            durationUnit: item.durationUnit,
            expireDate: item.expireDate,
            priceCents: item.priceCents,
            colorHex: item.colorHex,
            note: item.note.trimmingCharacters(in: .whitespaces),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .expiryItems, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "到期记录已更新" : "已添加到期记录")
        triggerBackgroundSync()
    }

    func deleteExpiryItem(_ id: String) {
        guard var target = snapshot.expiryItems.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .expiryItems, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除该记录")
        triggerBackgroundSync()
    }

    /// 会员/商品一键续费一周期，可选同步记一笔支出账单
    func renewExpiryItem(
        _ item: ExpiryItem,
        newStartDate: String,
        newExpireDate: String,
        priceCents: Int64,
        alsoRecordBill: Bool,
        billAccountId: String?,
        billCategoryId: String?
    ) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        var updated = item
        updated.startDate = newStartDate
        updated.expireDate = newExpireDate
        updated.priceCents = max(0, priceCents)
        updated.updatedAt = now
        db.upsert(table: .expiryItems, id: updated.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: updated)

        if alsoRecordBill && priceCents > 0 {
            let accId = billAccountId?.nilIfBlank ?? snapshot.accounts.first?.id ?? ""
            let catId = billCategoryId?.nilIfBlank
                ?? snapshot.categories.first(where: { $0.enabled && $0.kind == "EXPENSE" && ($0.name.contains("娱乐") || $0.name.contains("购物") || $0.name.contains("日用")) })?.id
                ?? snapshot.categories.first(where: { $0.enabled && $0.kind == "EXPENSE" })?.id
            if !accId.isEmpty {
                let tx = LedgerTransaction(
                    id: LuminaFormat.genId("tx"),
                    ledgerId: activeLedgerId,
                    type: "EXPENSE",
                    amountCents: priceCents,
                    feeCents: 0,
                    categoryId: catId,
                    accountId: accId,
                    targetAccountId: nil,
                    occurredAt: now,
                    note: "续费：\(item.name)（至 \(newExpireDate.replacingOccurrences(of: "-", with: "."))）",
                    createdBy: uid,
                    updatedBy: uid,
                    createdAt: now,
                    updatedAt: now,
                    deletedAt: nil
                )
                db.saveTransactionWithBalance(tx, previous: nil)
            }
        }
        reloadSnapshot()
        let msg = (alsoRecordBill && priceCents > 0)
            ? "已续费至 \(newExpireDate.replacingOccurrences(of: "-", with: ".")) 并记账"
            : "已顺延到期日至 \(newExpireDate.replacingOccurrences(of: "-", with: "."))"
        showToast(msg, durationSec: 1.2)
        triggerBackgroundSync()
    }

    // MARK: - Timeline Events & Todo Tasks

    func saveTimelineEvent(_ item: TimelineEvent) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.timelineEvents.first(where: { $0.id == item.id }) : nil
        let row = TimelineEvent(
            id: isEdit ? item.id : LuminaFormat.genId("tl"),
            userId: uid,
            title: item.title.trimmingCharacters(in: .whitespaces),
            eventDate: item.eventDate,
            startTime: item.startTime,
            endTime: item.endTime?.nilIfBlank,
            durationSeconds: item.durationSeconds,
            category: item.category,
            iconKey: item.iconKey,
            colorHex: item.colorHex,
            repeatRule: item.repeatRule.trimmingCharacters(in: .whitespaces),
            note: item.note.trimmingCharacters(in: .whitespaces),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .timelineEvents, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "时间线记录已更新" : "已记录到时间线", durationSec: 0.7)
        triggerBackgroundSync()
    }

    func deleteTimelineEvent(_ id: String) {
        guard var target = snapshot.timelineEvents.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .timelineEvents, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除时间线记录")
        triggerBackgroundSync()
    }

    func saveTodoTask(_ item: TodoTask) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.todoTasks.first(where: { $0.id == item.id }) : nil
        let row = TodoTask(
            id: isEdit ? item.id : LuminaFormat.genId("td"),
            userId: uid,
            title: item.title.trimmingCharacters(in: .whitespaces),
            category: item.category,
            dueDate: item.dueDate?.nilIfBlank,
            dueTime: item.dueTime?.nilIfBlank,
            repeatLabel: item.repeatLabel.trimmingCharacters(in: .whitespaces),
            subtasksJson: item.subtasksJson,
            isCompleted: item.isCompleted,
            completedAt: item.completedAt,
            colorHex: item.colorHex,
            note: item.note.trimmingCharacters(in: .whitespaces),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .todoTasks, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "待办已更新" : "已添加待办任务", durationSec: 0.7)
        triggerBackgroundSync()
    }

    func toggleTodoCompleted(_ item: TodoTask) {
        var next = item
        let now = Date.nowMs
        if item.completed {
            next.isCompleted = 0
            next.completedAt = nil
        } else {
            next.isCompleted = 1
            next.completedAt = now
        }
        next.updatedAt = now
        db.upsert(table: .todoTasks, id: next.id, scopeId: next.userId, updatedAt: now, deletedAt: nil, value: next)
        reloadSnapshot()
        triggerBackgroundSync()
    }

    func deleteTodoTask(_ id: String) {
        guard var target = snapshot.todoTasks.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .todoTasks, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除待办任务")
        triggerBackgroundSync()
    }

    // MARK: - Good Items (好物清单)

    func saveGoodItem(_ item: GoodItem) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        let isEdit = !item.id.isEmpty
        let prev = isEdit ? snapshot.goodItems.first(where: { $0.id == item.id }) : nil
        let resolvedLastPurchase = item.lastPurchasedAt?.nilIfBlank ?? prev?.lastPurchasedAt?.nilIfBlank ?? LuminaFormat.todayYmd()
        let row = GoodItem(
            id: isEdit ? item.id : LuminaFormat.genId("good"),
            userId: uid,
            name: item.name.trimmingCharacters(in: .whitespaces),
            brand: item.brand.trimmingCharacters(in: .whitespaces),
            channel: item.channel.trimmingCharacters(in: .whitespaces).isEmpty ? "其他" : item.channel.trimmingCharacters(in: .whitespaces),
            shop: item.shop.trimmingCharacters(in: .whitespaces),
            priceCents: max(0, item.priceCents),
            category: item.category.trimmingCharacters(in: .whitespaces).isEmpty ? "其他" : item.category.trimmingCharacters(in: .whitespaces),
            quantity: max(1, item.quantity),
            rating: min(5, max(1, item.rating)),
            note: item.note.trimmingCharacters(in: .whitespaces),
            lastPurchasedAt: resolvedLastPurchase,
            repurchaseCount: max(0, item.repurchaseCount),
            createdAt: prev?.createdAt ?? now,
            updatedAt: now,
            deletedAt: nil
        )
        db.upsert(table: .goodItems, id: row.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: row)
        reloadSnapshot()
        showToast(isEdit ? "好物已更新" : "已添加至好物清单", durationSec: 0.7)
        triggerBackgroundSync()
    }

    /// 好物复购 +1（更新上次购买日期为今天、复购次数 +1、数量 +1，可选同步记账）
    func repurchaseGoodItem(
        _ item: GoodItem,
        alsoRecordBill: Bool,
        billAccountId: String?,
        billCategoryId: String?
    ) {
        guard let uid = currentUser?.id else { return }
        let now = Date.nowMs
        var updated = item
        updated.lastPurchasedAt = LuminaFormat.todayYmd()
        updated.repurchaseCount = max(0, item.repurchaseCount) + 1
        updated.quantity = max(1, item.quantity) + 1
        updated.updatedAt = now
        db.upsert(table: .goodItems, id: updated.id, scopeId: uid, updatedAt: now, deletedAt: nil, value: updated)

        if alsoRecordBill && item.priceCents > 0 {
            let accId = billAccountId?.nilIfBlank ?? snapshot.accounts.first?.id ?? ""
            let catId = billCategoryId?.nilIfBlank
                ?? snapshot.categories.first(where: { $0.enabled && $0.kind == "EXPENSE" && ($0.name.contains("购物") || $0.name.contains("日用")) })?.id
                ?? snapshot.categories.first(where: { $0.enabled && $0.kind == "EXPENSE" })?.id
            if !accId.isEmpty {
                let tx = LedgerTransaction(
                    id: LuminaFormat.genId("tx"),
                    ledgerId: activeLedgerId,
                    type: "EXPENSE",
                    amountCents: item.priceCents,
                    feeCents: 0,
                    categoryId: catId,
                    accountId: accId,
                    targetAccountId: nil,
                    occurredAt: now,
                    note: "复购好物：\(item.name)",
                    createdBy: uid,
                    updatedBy: uid,
                    createdAt: now,
                    updatedAt: now,
                    deletedAt: nil
                )
                db.saveTransactionWithBalance(tx, previous: nil)
            }
        }
        reloadSnapshot()
        let nextCnt = updated.repurchaseCount
        showToast((alsoRecordBill && item.priceCents > 0) ? "已复购第 \(nextCnt) 次并记账" : "已记录复购（累计 \(nextCnt) 次）", durationSec: 1.1)
        triggerBackgroundSync()
    }

    func deleteGoodItem(_ id: String) {
        guard var target = snapshot.goodItems.first(where: { $0.id == id }) else { return }
        let now = Date.nowMs
        target.deletedAt = now
        target.updatedAt = now
        db.upsert(table: .goodItems, id: target.id, scopeId: target.userId, updatedAt: now, deletedAt: now, value: target)
        reloadSnapshot()
        showToast("已删除该好物")
        triggerBackgroundSync()
    }

    func saveGoodItemChannels(_ list: [String]) {
        prefs.goodItemChannels = list
        goodItemChannels = prefs.goodItemChannels
    }

    func saveGoodItemCategories(_ list: [String]) {
        prefs.goodItemCategories = list
        goodItemCategories = prefs.goodItemCategories
    }

    // MARK: - Friends & Multi-Ledgers

    func refreshFriends() async {
        guard isLoggedIn, !prefs.authToken.isEmpty else { return }
        let gen = authSessionGeneration
        do {
            let res = try await api.getFriends(token: prefs.authToken)
            guard gen == authSessionGeneration else { return }
            friendsState = FriendsState(
                friends: res.friends ?? [],
                incoming: res.incoming ?? [],
                outgoing: res.outgoing ?? []
            )
        } catch {}
    }

    func sendFriendRequest(_ username: String) async {
        do {
            let res = try await api.sendFriendRequest(token: prefs.authToken, username: username)
            await refreshFriends()
            showToast(res.message ?? "好友申请已发送")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func respondFriendRequest(friendshipId: String, accept: Bool) async {
        do {
            _ = try await api.respondFriendRequest(token: prefs.authToken, friendshipId: friendshipId, accept: accept)
            await refreshFriends()
            showToast(accept ? "已同意好友申请" : "已拒绝申请")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func removeFriend(_ friendshipId: String) async {
        do {
            _ = try await api.removeFriend(token: prefs.authToken, friendshipId: friendshipId)
            await refreshFriends()
            showToast("已移除好友")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func createLedger(
        name: String,
        description: String,
        isShared: Bool,
        colorHex: String,
        ledgerType: String = "DAILY",
        displayMode: String = "MONTHLY"
    ) async {
        do {
            let res = try await api.createLedger(
                token: prefs.authToken,
                name: name,
                description: description,
                isShared: isShared,
                colorHex: colorHex,
                ledgerType: ledgerType,
                displayMode: displayMode
            )
            if let list = res.ledgers, !list.isEmpty {
                db.replaceLedgers(list)
                ledgers = list
            }
            if let newId = res.ledgerId {
                activeLedgerId = newId
                prefs.activeLedgerId = newId
            }
            await syncNow(forceFullPull: true, silent: true)
            showToast("账本已创建")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func renameLedger(
        ledgerId: String,
        name: String,
        description: String,
        ledgerType: String? = nil,
        displayMode: String? = nil,
        colorHex: String? = nil
    ) async {
        do {
            let res = try await api.updateLedger(
                token: prefs.authToken,
                ledgerId: ledgerId,
                name: name,
                description: description,
                ledgerType: ledgerType,
                displayMode: displayMode,
                colorHex: colorHex
            )
            if let list = res.ledgers, !list.isEmpty {
                db.replaceLedgers(list)
                ledgers = list
            }
            showToast("账本已更新")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func toggleLedgerDisplayMode(_ ledger: LedgerBook) async {
        let nextMode: LedgerDisplayMode = ledger.isAllTimeDisplay ? .monthly : .allTime
        await renameLedger(
            ledgerId: ledger.id,
            name: ledger.name,
            description: ledger.description,
            ledgerType: ledger.ledgerType,
            displayMode: nextMode.rawValue,
            colorHex: ledger.colorHex
        )
    }

    func deleteLedger(_ ledgerId: String) async {
        do {
            let res = try await api.deleteLedger(token: prefs.authToken, ledgerId: ledgerId)
            if let list = res.ledgers, !list.isEmpty {
                db.replaceLedgers(list)
                ledgers = list
                activeLedgerId = resolveActiveLedgerId(preferred: activeLedgerId, list: list)
                prefs.activeLedgerId = activeLedgerId
                reloadSnapshot()
            }
            showToast("账本已删除")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func shareLedger(ledgerId: String, friendUserId: String) async {
        do {
            let res = try await api.shareLedger(token: prefs.authToken, ledgerId: ledgerId, friendUserId: friendUserId)
            if let list = res.ledgers {
                db.replaceLedgers(list)
                ledgers = list
            }
            showToast("已共享给好友")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    func removeLedgerMember(ledgerId: String, memberUserId: String) async {
        do {
            let res = try await api.removeLedgerMember(token: prefs.authToken, ledgerId: ledgerId, memberUserId: memberUserId)
            if let list = res.ledgers {
                db.replaceLedgers(list)
                ledgers = list
            }
            showToast("已移除成员")
        } catch {
            showToast(error.localizedDescription, isError: true, durationSec: 1.8)
        }
    }

    // MARK: - Local iOS Notifications (Daily + Anniversary + Memo + Custom Date)

    func saveCustomReminder(_ item: CustomDateReminder) {
        var list = customReminders
        let finalItem = CustomDateReminder(
            id: item.id.isEmpty ? LuminaFormat.genId("crm") : item.id,
            title: item.title.trimmingCharacters(in: .whitespaces).isEmpty ? "自定义提醒" : item.title.trimmingCharacters(in: .whitespaces),
            note: item.note.trimmingCharacters(in: .whitespaces),
            triggerAtMillis: item.triggerAtMillis,
            enabled: item.enabled
        )
        list.removeAll { $0.id == finalItem.id }
        list.append(finalItem)
        prefs.customReminders = list
        customReminders = prefs.customReminders
        syncAllLocalReminders()
        showToast("已设置自定义提醒")
    }

    func toggleCustomReminder(_ item: CustomDateReminder) {
        var updated = item
        updated.enabled.toggle()
        saveCustomReminder(updated)
    }

    func deleteCustomReminder(_ id: String) {
        var list = customReminders
        list.removeAll { $0.id == id }
        prefs.customReminders = list
        customReminders = prefs.customReminders
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["custom_\(id)"])
        showToast("已删除自定义提醒")
    }

    func updateDailyReminder(_ cfg: DailyReminderConfig) {
        dailyReminder = cfg
        prefs.dailyReminder = cfg
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["daily_ledger_reminder"])
        if cfg.enabled {
            center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                if !granted {
                    Task { @MainActor [weak self] in
                        self?.showToast("通知权限未开启，请在系统设置中允许 Heynote 通知", isError: true, durationSec: 2.2)
                    }
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "Heynote 提醒"
                content.body = cfg.message
                content.sound = .default
                var dateComp = DateComponents()
                dateComp.hour = cfg.hour
                dateComp.minute = cfg.minute
                dateComp.second = 0
                let trigger = UNCalendarNotificationTrigger(dateMatching: dateComp, repeats: true)
                let req = UNNotificationRequest(identifier: "daily_ledger_reminder", content: content, trigger: trigger)
                center.add(req)
            }
        }
        showToast(cfg.enabled ? "已开启每日 \(cfg.formattedTime) 提醒" : "已关闭每日记账提醒")
    }

    func sendTestNotification() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            if !granted {
                Task { @MainActor [weak self] in
                    self?.showToast("通知权限未开启，请在系统设置中允许 Heynote 通知", isError: true, durationSec: 2.2)
                }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "Heynote 测试通知"
            content.body = "通知权限正常，到点将准时提醒您记账、纪念日与自定义日程。"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
            center.add(UNNotificationRequest(identifier: "test_notif_\(UUID().uuidString)", content: content, trigger: trigger))
        }
        showToast("2 秒后将弹出测试通知")
    }

    func updateModuleReminderConfig(_ cfg: AppModuleReminderConfig) {
        moduleReminderConfig = cfg
        prefs.moduleReminderConfig = cfg
        syncAllLocalReminders()
        showToast("全模块提醒设置已保存")
    }

    func syncAllLocalReminders() {
        let center = UNUserNotificationCenter.current()
        let nowMs = Date.nowMs
        let snap = snapshot
        let customs = customReminders
        let modCfg = moduleReminderConfig

        center.getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    if granted {
                        Self.scheduleAllReminders(snapshot: snap, customs: customs, modCfg: modCfg, nowMs: nowMs)
                    }
                }
            } else if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
                Self.scheduleAllReminders(snapshot: snap, customs: customs, modCfg: modCfg, nowMs: nowMs)
            }
        }
    }

    nonisolated private static func scheduleAllReminders(
        snapshot: LedgerSnapshot,
        customs: [CustomDateReminder],
        modCfg: AppModuleReminderConfig,
        nowMs: Int64
    ) {
        let center = UNUserNotificationCenter.current()
        let nowDate = Date(ms: nowMs)
        let cal = Calendar.current

        // Clear all previously scheduled managed notifications (except daily_ledger_reminder)
        center.getPendingNotificationRequests { pending in
            let managedIds = pending
                .map { $0.identifier }
                .filter { $0 != "daily_ledger_reminder" && !$0.hasPrefix("test_notif_") }
            if !managedIds.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: managedIds)
            }

            // 1. 纪念日精准提前提醒（支持提前 X 天 X 小时 + 每年顺延）
            for ann in snapshot.anniversaries {
                guard let rawRem = ann.reminderAt else { continue }
                let trigMs: Int64
                if rawRem <= nowMs && ann.repeatYearly == 1 {
                    let leadSec = TimeInterval(ann.remindDaysBefore * 86400 + ann.remindHoursBefore * 3600)
                    let baseDt = Date(ms: rawRem).addingTimeInterval(leadSec)
                    let bc = cal.dateComponents([.hour, .minute], from: baseDt)
                    trigMs = LunarCalendarHelper.computeReminderTriggerMs(
                        isLunar: ann.isLunar == 1,
                        year: ann.year,
                        month: ann.month,
                        day: ann.day,
                        isLeap: ann.isLeapMonth == 1,
                        repeatYearly: true,
                        daysBefore: ann.remindDaysBefore,
                        hoursBefore: ann.remindHoursBefore,
                        baseHour: bc.hour ?? 9,
                        baseMinute: bc.minute ?? 0,
                        now: nowDate
                    )
                } else {
                    trigMs = rawRem
                }
                if trigMs > nowMs {
                    let leadTxt = LunarCalendarHelper.formatAdvanceLabel(days: ann.remindDaysBefore, hours: ann.remindHoursBefore)
                    let body = ann.note.isEmpty ? "「\(ann.title)」即将到来（\(leadTxt)），提前准备一份心意吧 ✨" : ann.note
                    scheduleOneShotNotification(id: "ann_\(ann.id)", title: "Heynote · 重要日子将至", body: body, atMs: trigMs)
                }
            }

            // 2. 备忘录精准提醒
            for memo in snapshot.memos {
                if let rem = memo.reminderAt, rem > nowMs {
                    let label = memo.title.isEmpty ? memo.tag : memo.title
                    let body = memo.content.isEmpty ? "别忘了查看「\(label)」" : "别忘了「\(label)」：\(String(memo.content.prefix(70)))"
                    scheduleOneShotNotification(id: "memo_\(memo.id)", title: "Heynote · 备忘小纸条", body: body, atMs: rem)
                }
            }

            // 3. 自定义日期提醒
            for crm in customs where crm.enabled && crm.triggerAtMillis > nowMs {
                let body = crm.note.isEmpty ? "「\(crm.title)」设定的提醒时间到了~" : "「\(crm.title)」\(crm.note)"
                scheduleOneShotNotification(id: "custom_\(crm.id)", title: "Heynote · 日程提醒", body: body, atMs: crm.triggerAtMillis)
            }

            // 4. 周期账单与分期还款提醒
            if modCfg.recurringBillEnabled {
                let leadDays = min(7, max(0, modCfg.recurringDaysBefore))
                for bill in snapshot.recurringBills.filter({ $0.isActive == 1 && !$0.isCompletedInstallment && !$0.isExpiredByEndDate }).prefix(10) {
                    let dueDay = cal.startOfDay(for: Date(ms: bill.nextRunAt))
                    if let remDay = cal.date(byAdding: .day, value: -leadDays, to: dueDay) {
                        var comps = cal.dateComponents([.year, .month, .day], from: remDay)
                        comps.hour = 9; comps.minute = 30
                        if let trig = cal.date(from: comps), trig.ms > nowMs {
                            let whenTxt = leadDays == 0 ? "今天" : (leadDays == 1 ? "明天" : "\(leadDays) 天后")
                            let kind = bill.isInstallment ? "分期还款" : "周期账单"
                            let body = "「\(bill.title)」\(LuminaFormat.yuan(bill.amountCents)) 将于\(whenTxt)入账，记得确认账户余额哦"
                            scheduleOneShotNotification(id: "mod_rec_\(bill.id)", title: "Heynote · \(kind)即将到期", body: body, atMs: trig.ms)
                        }
                    }
                }
            }

            // 5. 待报销每周提醒（每周五 15:00）
            if modCfg.reimburseWeeklyEnabled {
                let pending = snapshot.transactions.filter { $0.reimbursable }
                if !pending.isEmpty {
                    let total = pending.reduce(Int64(0)) { $0 + $1.amountCents }
                    let content = UNMutableNotificationContent()
                    content.title = "Heynote · 还有 \(pending.count) 笔待报销"
                    content.body = "累计 \(LuminaFormat.yuan(total)) 等待报销，趁周末前提交单据早点回血吧"
                    content.sound = .default
                    var dc = DateComponents()
                    dc.weekday = 6 // Friday (1=Sun..7=Sat)
                    dc.hour = 15; dc.minute = 0
                    let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
                    center.add(UNNotificationRequest(identifier: "mod_reimburse_weekly", content: content, trigger: trigger))
                }
            }

            // 6. 会员与商品保质期到期提醒
            if modCfg.expiryEnabled {
                let leadDays = min(30, max(1, modCfg.expiryDaysBefore))
                for ex in snapshot.expiryItems.prefix(12) {
                    let expDay = LuminaFormat.date(fromYmd: ex.expireDate)
                    if let remDay = cal.date(byAdding: .day, value: -leadDays, to: expDay) {
                        var comps = cal.dateComponents([.year, .month, .day], from: remDay)
                        comps.hour = 10; comps.minute = 0
                        if let trig = cal.date(from: comps), trig.ms > nowMs {
                            let isProd = ex.itemType == "PRODUCT"
                            let title = isProd ? "Heynote · 商品保质期提醒" : "Heynote · 会员即将到期"
                            let body = isProd
                                ? "「\(ex.name)」还有 \(leadDays) 天过保质期（\(ex.expireDate)），记得尽快使用哦"
                                : "「\(ex.name)」还有 \(leadDays) 天到期（\(ex.expireDate)），记得决定是否续费或关闭自动扣费"
                            scheduleOneShotNotification(id: "mod_exp_\(ex.id)", title: title, body: body, atMs: trig.ms)
                        }
                    }
                }
            }

            // 7. 存钱计划每周打卡（每周日 20:00）
            if modCfg.savingsWeeklyEnabled, let plan = snapshot.savingsPlans.first {
                let saved = snapshot.savingsRecords.filter { $0.planId == plan.id }
                    .reduce(Int64(0)) { $0 + ($1.type == "DEPOSIT" ? $1.amountCents : -$1.amountCents) }
                let gap = max(Int64(0), plan.targetCents - saved)
                let content = UNMutableNotificationContent()
                content.title = "Heynote · 存钱小目标打卡"
                content.body = gap > 0
                    ? "距离「\(plan.name)」还差 \(LuminaFormat.yuan(gap))，今天顺手存一笔，离小目标更近一步"
                    : "「\(plan.name)」已存 \(LuminaFormat.yuan(saved))，周末顺手打卡存一笔吧"
                content.sound = .default
                var dc = DateComponents()
                dc.weekday = 1 // Sunday
                dc.hour = 20; dc.minute = 0
                let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
                center.add(UNNotificationRequest(identifier: "mod_savings_weekly", content: content, trigger: trigger))
            }

            // 8. 时间线日程（提前 15 分钟） & 待办晚间复盘（20:30）
            if modCfg.timelineTodoEnabled {
                let todayYmd = LuminaFormat.todayYmd()
                for ev in snapshot.timelineEvents.filter({ $0.eventDate >= todayYmd }).prefix(8) {
                    let parts = ev.startTime.split(separator: ":").compactMap { Int($0) }
                    if parts.count >= 2 {
                        let d = LuminaFormat.date(fromYmd: ev.eventDate)
                        var comps = cal.dateComponents([.year, .month, .day], from: d)
                        comps.hour = parts[0]; comps.minute = parts[1]
                        if let startDt = cal.date(from: comps) {
                            let trigMs = startDt.addingTimeInterval(-15 * 60).ms
                            if trigMs > nowMs {
                                scheduleOneShotNotification(
                                    id: "mod_tl_\(ev.id)",
                                    title: "Heynote · 日程即将开始",
                                    body: "15 分钟后：「\(ev.title)」（\(ev.startTime)），准备好切换状态吧",
                                    atMs: trigMs
                                )
                            }
                        }
                    }
                }
                let pendingTodos = snapshot.todoTasks.filter { !$0.completed }
                if !pendingTodos.isEmpty {
                    let content = UNMutableNotificationContent()
                    content.title = "Heynote · 今日待办轻复盘"
                    content.body = "还有 \(pendingTodos.count) 项待办等待完成，睡前收尾一下更有成就感 ✓"
                    content.sound = .default
                    var dc = DateComponents()
                    dc.hour = 20; dc.minute = 30
                    let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
                    center.add(UNNotificationRequest(identifier: "mod_todo_evening", content: content, trigger: trigger))
                }
            }

            // 9. 资产陪伴周年提醒
            if modCfg.assetAnniversaryEnabled {
                let curYear = cal.component(.year, from: nowDate)
                for oa in snapshot.ownedAssets.filter({ $0.status == "IN_USE" }).prefix(6) {
                    let pDate = LuminaFormat.date(fromYmd: oa.purchaseDate)
                    var comps = cal.dateComponents([.month, .day], from: pDate)
                    let pYear = cal.component(.year, from: pDate)
                    comps.year = curYear; comps.hour = 10; comps.minute = 0
                    var target = cal.date(from: comps)
                    if let t = target, t <= nowDate {
                        comps.year = curYear + 1
                        target = cal.date(from: comps)
                    }
                    if let t = target {
                        let yrs = max(1, (comps.year ?? curYear) - pYear)
                        let daily = String(format: "%.2f", oa.dailyYuan)
                        scheduleOneShotNotification(
                            id: "mod_asset_\(oa.id)",
                            title: "Heynote · 物品陪伴纪念日",
                            body: "「\(oa.name)」即将陪伴你满 \(yrs) 年，日均成本仅 ¥\(daily)，超值回本！",
                            atMs: t.ms
                        )
                    }
                }
            }

            // 10. 好物清单每月 1 日补货巡检提醒
            if modCfg.goodItemRestockEnabled && !snapshot.goodItems.isEmpty {
                let sample = snapshot.goodItems.first(where: { $0.rating >= 5 })?.name ?? snapshot.goodItems[0].name
                let content = UNMutableNotificationContent()
                content.title = "Heynote · 好物补货小清单"
                content.body = "你收藏的 \(snapshot.goodItems.count) 件好物（如「\(sample)」）快用完了吗？趁有优惠可以安心回购~"
                content.sound = .default
                var dc = DateComponents()
                dc.day = 1; dc.hour = 11; dc.minute = 0
                let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
                center.add(UNNotificationRequest(identifier: "mod_good_restock", content: content, trigger: trigger))
            }
        }
    }

    nonisolated private static func scheduleOneShotNotification(id: String, title: String, body: String, atMs: Int64) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        var comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date(ms: atMs))
        comps.second = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
