import Foundation

final class PreferencesManager {
    static let shared = PreferencesManager()
    private let defaults = UserDefaults.standard

    static let defaultAssetCategories = ["电子设备", "数码配件", "居家家电", "服饰箱包", "交通工具", "其他"]
    static let defaultSavingsLocations = ["微信", "支付宝", "银行卡", "小荷包", "现金"]
    static let defaultGoodItemChannels = ["淘宝", "京东", "拼多多", "抖音", "线下", "其他"]
    static let defaultGoodItemCategories = ["厨房", "日用", "家居", "医药", "数码", "服饰", "美食", "其他"]

    private enum Keys {
        static let authToken = "lumina_ios_auth_token"
        static let userProfile = "lumina_ios_user_profile"
        static let savedAccounts = "lumina_ios_saved_accounts"
        static let activeLedgerId = "lumina_ios_active_ledger_id"
        static let lastSyncAt = "lumina_ios_last_sync_at"
        static let syncSchemaVersion = "lumina_ios_sync_schema_version"
        static let themeStyle = "lumina_ios_theme_style"
        static let hideAmounts = "lumina_ios_hide_amounts"
        static let hapticEnabled = "lumina_ios_haptic_enabled"
        static let autoReimburseMemoEnabled = "lumina_ios_auto_reimburse_memo"
        static let customBgPath = "lumina_ios_custom_bg_path"
        static let customBgVeil = "lumina_ios_custom_bg_veil"
        static let assetCategories = "lumina_ios_asset_categories"
        static let savingsLocations = "lumina_ios_savings_locations"
        static let goodItemChannels = "lumina_ios_good_item_channels"
        static let goodItemCategories = "lumina_ios_good_item_categories"
        static let dailyReminder = "lumina_ios_daily_reminder"
        static let moduleReminderConfig = "lumina_ios_module_reminder_config"
        static let customReminders = "lumina_ios_custom_reminders"
        static let appHubLayoutConfig = "lumina_ios_app_hub_layout_v1"
    }

    var authToken: String {
        get { defaults.string(forKey: Keys.authToken) ?? "" }
        set { defaults.set(newValue, forKey: Keys.authToken) }
    }

    var savedUser: UserProfile? {
        get {
            guard let data = defaults.data(forKey: Keys.userProfile) else { return nil }
            return try? JSONDecoder().decode(UserProfile.self, from: data)
        }
        set {
            if let v = newValue, let data = try? JSONEncoder().encode(v) {
                defaults.set(data, forKey: Keys.userProfile)
            } else {
                defaults.removeObject(forKey: Keys.userProfile)
            }
        }
    }

    var savedAccounts: [SavedAccount] {
        get {
            guard let data = defaults.data(forKey: Keys.savedAccounts),
                  let list = try? JSONDecoder().decode([SavedAccount].self, from: data) else { return [] }
            return list.sorted { $0.lastUsedAt > $1.lastUsedAt }
        }
        set {
            if let data = try? JSONEncoder().encode(Array(newValue.prefix(10))) {
                defaults.set(data, forKey: Keys.savedAccounts)
            }
        }
    }

    func upsertSavedAccount(_ acc: SavedAccount) {
        var list = savedAccounts.filter { $0.userId != acc.userId && $0.username.uppercased() != acc.username.uppercased() }
        list.insert(acc, at: 0)
        savedAccounts = list
    }

    func removeSavedAccount(userId: String) {
        savedAccounts = savedAccounts.filter { $0.userId != userId }
    }

    var activeLedgerId: String {
        get { defaults.string(forKey: Keys.activeLedgerId) ?? "" }
        set { defaults.set(newValue, forKey: Keys.activeLedgerId) }
    }

    var lastSyncAt: Int64 {
        get { Int64(defaults.integer(forKey: Keys.lastSyncAt)) }
        set { defaults.set(Int(newValue), forKey: Keys.lastSyncAt) }
    }

    // Store Int64 safely as NSNumber so millisecond timestamps never truncate on 32-bit
    func getLastSyncAtMs() -> Int64 {
        (defaults.object(forKey: Keys.lastSyncAt) as? NSNumber)?.int64Value ?? 0
    }

    func setLastSyncAtMs(_ value: Int64) {
        defaults.set(NSNumber(value: value), forKey: Keys.lastSyncAt)
    }

    var syncSchemaVersion: Int {
        get { defaults.integer(forKey: Keys.syncSchemaVersion) }
        set { defaults.set(newValue, forKey: Keys.syncSchemaVersion) }
    }

    var themeStyleRaw: String {
        get { defaults.string(forKey: Keys.themeStyle) ?? "LAVENDER_WHITE" }
        set { defaults.set(newValue, forKey: Keys.themeStyle) }
    }

    var hideAmounts: Bool {
        get { defaults.bool(forKey: Keys.hideAmounts) }
        set { defaults.set(newValue, forKey: Keys.hideAmounts) }
    }

    var hapticEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.hapticEnabled) == nil { return true }
            return defaults.bool(forKey: Keys.hapticEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.hapticEnabled) }
    }

    var autoReimburseMemoEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.autoReimburseMemoEnabled) == nil { return true }
            return defaults.bool(forKey: Keys.autoReimburseMemoEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.autoReimburseMemoEnabled) }
    }

    var customBgPath: String? {
        get { defaults.string(forKey: Keys.customBgPath)?.nilIfBlank }
        set {
            if let v = newValue?.nilIfBlank { defaults.set(v, forKey: Keys.customBgPath) }
            else { defaults.removeObject(forKey: Keys.customBgPath) }
        }
    }

    var customBgVeilAlpha: Double {
        get {
            let v = defaults.double(forKey: Keys.customBgVeil)
            return v == 0 ? 0.72 : min(max(v, 0.25), 0.92)
        }
        set { defaults.set(min(max(newValue, 0.25), 0.92), forKey: Keys.customBgVeil) }
    }

    var assetCategories: [String] {
        get {
            let list = defaults.stringArray(forKey: Keys.assetCategories) ?? Self.defaultAssetCategories
            return list.isEmpty ? Self.defaultAssetCategories : list
        }
        set {
            var clean = Array(NSOrderedSet(array: newValue.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "全部" })) as? [String] ?? []
            clean.removeAll { $0 == "其他" }
            clean.append("其他")
            defaults.set(clean, forKey: Keys.assetCategories)
        }
    }

    var savingsLocations: [String] {
        get {
            let list = defaults.stringArray(forKey: Keys.savingsLocations) ?? Self.defaultSavingsLocations
            return list.isEmpty ? Self.defaultSavingsLocations : list
        }
        set {
            let clean = Array(NSOrderedSet(array: newValue.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })) as? [String] ?? []
            defaults.set(clean.isEmpty ? Self.defaultSavingsLocations : clean, forKey: Keys.savingsLocations)
        }
    }

    var goodItemChannels: [String] {
        get {
            let list = defaults.stringArray(forKey: Keys.goodItemChannels) ?? Self.defaultGoodItemChannels
            return list.isEmpty ? Self.defaultGoodItemChannels : list
        }
        set {
            var clean = Array(NSOrderedSet(array: newValue.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "全部" })) as? [String] ?? []
            clean.removeAll { $0 == "其他" }
            clean.append("其他")
            defaults.set(clean, forKey: Keys.goodItemChannels)
        }
    }

    var goodItemCategories: [String] {
        get {
            let list = defaults.stringArray(forKey: Keys.goodItemCategories) ?? Self.defaultGoodItemCategories
            return list.isEmpty ? Self.defaultGoodItemCategories : list
        }
        set {
            var clean = Array(NSOrderedSet(array: newValue.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "全部" })) as? [String] ?? []
            clean.removeAll { $0 == "其他" }
            clean.append("其他")
            defaults.set(clean, forKey: Keys.goodItemCategories)
        }
    }

    var dailyReminder: DailyReminderConfig {
        get {
            guard let data = defaults.data(forKey: Keys.dailyReminder),
                  let cfg = try? JSONDecoder().decode(DailyReminderConfig.self, from: data) else {
                return DailyReminderConfig()
            }
            return cfg
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.dailyReminder)
            }
        }
    }

    var moduleReminderConfig: AppModuleReminderConfig {
        get {
            guard let data = defaults.data(forKey: Keys.moduleReminderConfig),
                  let cfg = try? JSONDecoder().decode(AppModuleReminderConfig.self, from: data) else {
                return AppModuleReminderConfig()
            }
            return cfg
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.moduleReminderConfig)
            }
        }
    }

    var customReminders: [CustomDateReminder] {
        get {
            guard let data = defaults.data(forKey: Keys.customReminders),
                  let list = try? JSONDecoder().decode([CustomDateReminder].self, from: data) else { return [] }
            return list.sorted { $0.triggerAtMillis < $1.triggerAtMillis }
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.customReminders)
            }
        }
    }

    var appHubLayoutConfig: AppHubLayoutConfig {
        get {
            guard let data = defaults.data(forKey: Keys.appHubLayoutConfig),
                  let cfg = try? JSONDecoder().decode(AppHubLayoutConfig.self, from: data) else {
                return AppHubLayoutConfig()
            }
            return cfg
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.appHubLayoutConfig)
            }
        }
    }

    func saveSession(token: String, user: UserProfile) {
        authToken = token
        savedUser = user
        upsertSavedAccount(
            SavedAccount(
                userId: user.id,
                username: user.username.uppercased(),
                displayName: user.displayName,
                motto: user.motto,
                avatarUrl: user.avatarUrl,
                token: token,
                isAdmin: user.isAdmin,
                lastUsedAt: Date.nowMs
            )
        )
    }

    func clearSession() {
        authToken = ""
        savedUser = nil
        activeLedgerId = ""
        setLastSyncAtMs(0)
    }
}

extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
