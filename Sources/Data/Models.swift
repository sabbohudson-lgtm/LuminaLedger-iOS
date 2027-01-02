import Foundation

// MARK: - Auth & Sharing Models

struct UserProfile: Codable, Equatable, Identifiable {
    var id: String
    var username: String
    var displayName: String
    var motto: String
    var avatarUrl: String?
    var isAdmin: Bool
    var createdAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id, username, displayName, motto, avatarUrl, isAdmin, createdAt
    }

    init(
        id: String,
        username: String,
        displayName: String,
        motto: String = "记录生活，遇见更好的自己",
        avatarUrl: String? = nil,
        isAdmin: Bool = false,
        createdAt: Int64? = nil
    ) {
        self.id = id
        self.username = username.uppercased()
        self.displayName = displayName
        self.motto = motto
        self.avatarUrl = avatarUrl
        self.isAdmin = isAdmin
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.username = (try c.decode(String.self, forKey: .username)).uppercased()
        self.displayName = (try? c.decode(String.self, forKey: .displayName)) ?? self.username
        self.motto = (try? c.decode(String.self, forKey: .motto)) ?? "记录生活，遇见更好的自己"
        self.avatarUrl = try? c.decodeIfPresent(String.self, forKey: .avatarUrl)
        if let b = try? c.decode(Bool.self, forKey: .isAdmin) {
            self.isAdmin = b
        } else if let n = try? c.decode(Int.self, forKey: .isAdmin) {
            self.isAdmin = n == 1
        } else {
            self.isAdmin = self.username == "BISCUITS" || self.username == "BISCUIT"
        }
        self.createdAt = try? c.decodeIfPresent(Int64.self, forKey: .createdAt)
    }
}

struct SavedAccount: Codable, Equatable, Identifiable {
    var userId: String
    var username: String
    var displayName: String
    var motto: String
    var avatarUrl: String?
    var token: String
    var isAdmin: Bool
    var lastUsedAt: Int64

    var id: String { userId }
}

struct LedgerMember: Codable, Equatable, Identifiable {
    var userId: String
    var username: String
    var displayName: String
    var role: String

    var id: String { userId }
}

enum LedgerType: String, CaseIterable, Codable {
    case daily = "DAILY"
    case debt = "DEBT"
    case travel = "TRAVEL"
    case project = "PROJECT"
    case social = "SOCIAL"
    case custom = "CUSTOM"

    var label: String {
        switch self {
        case .daily: return "日常账本"
        case .debt: return "欠款往来"
        case .travel: return "旅行账本"
        case .project: return "项目专项"
        case .social: return "人情往来"
        case .custom: return "自定义"
        }
    }

    var shortLabel: String {
        switch self {
        case .daily: return "日常"
        case .debt: return "欠款"
        case .travel: return "旅行"
        case .project: return "专项"
        case .social: return "人情"
        case .custom: return "自定义"
        }
    }

    var defaultDisplayMode: LedgerDisplayMode {
        switch self {
        case .debt, .travel, .project, .social: return .allTime
        case .daily, .custom: return .monthly
        }
    }

    var defaultColorHex: String {
        switch self {
        case .daily: return "#7B7AF7"
        case .debt: return "#E57373"
        case .travel: return "#5B9BD5"
        case .project: return "#4DB6AC"
        case .social: return "#F0935B"
        case .custom: return "#9B8AF0"
        }
    }

    static func from(_ raw: String?) -> LedgerType {
        guard let raw else { return .daily }
        return LedgerType(rawValue: raw.uppercased()) ?? .daily
    }
}

enum LedgerDisplayMode: String, CaseIterable, Codable {
    case monthly = "MONTHLY"
    case allTime = "ALL_TIME"

    var label: String {
        self == .allTime ? "全部汇总显示" : "按月分别显示"
    }

    var shortLabel: String {
        self == .allTime ? "全部汇总" : "按月统计"
    }

    static func from(_ raw: String?) -> LedgerDisplayMode {
        raw?.uppercased() == "ALL_TIME" ? .allTime : .monthly
    }
}

struct LedgerBook: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var description: String
    var iconKey: String
    var colorHex: String
    var ledgerType: String
    var displayMode: String
    var ownerId: String
    var isShared: Bool
    var myRole: String
    var members: [LedgerMember]
    var createdAt: Int64
    var updatedAt: Int64

    var ledgerTypeEnum: LedgerType { LedgerType.from(ledgerType) }
    var displayModeEnum: LedgerDisplayMode { LedgerDisplayMode.from(displayMode) }
    var isAllTimeDisplay: Bool { displayModeEnum == .allTime }

    enum CodingKeys: String, CodingKey {
        case id, name, description, iconKey, colorHex, ledgerType, displayMode, ownerId, isShared, myRole, members, createdAt, updatedAt
    }

    init(
        id: String,
        name: String,
        description: String = "",
        iconKey: String = "book",
        colorHex: String = "#7B7AF7",
        ledgerType: String = "DAILY",
        displayMode: String = "MONTHLY",
        ownerId: String = "",
        isShared: Bool = false,
        myRole: String = "owner",
        members: [LedgerMember] = [],
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.iconKey = iconKey
        self.colorHex = colorHex
        self.ledgerType = ledgerType
        self.displayMode = displayMode
        self.ownerId = ownerId
        self.isShared = isShared
        self.myRole = myRole
        self.members = members
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.description = (try? c.decode(String.self, forKey: .description)) ?? ""
        self.iconKey = (try? c.decode(String.self, forKey: .iconKey)) ?? "book"
        self.colorHex = (try? c.decode(String.self, forKey: .colorHex)) ?? "#7B7AF7"
        self.ledgerType = (try? c.decode(String.self, forKey: .ledgerType)) ?? "DAILY"
        self.displayMode = (try? c.decode(String.self, forKey: .displayMode)) ?? "MONTHLY"
        self.ownerId = (try? c.decode(String.self, forKey: .ownerId)) ?? ""
        if let b = try? c.decode(Bool.self, forKey: .isShared) {
            self.isShared = b
        } else if let n = try? c.decode(Int.self, forKey: .isShared) {
            self.isShared = n == 1
        } else {
            self.isShared = false
        }
        self.myRole = (try? c.decode(String.self, forKey: .myRole)) ?? "owner"
        self.members = (try? c.decode([LedgerMember].self, forKey: .members)) ?? []
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
    }
}

struct FriendItem: Codable, Equatable, Identifiable {
    var friendshipId: String
    var userId: String
    var username: String
    var displayName: String
    var status: String
    var createdAt: Int64

    var id: String { friendshipId }
}

struct FriendsState: Equatable {
    var friends: [FriendItem] = []
    var incoming: [FriendItem] = []
    var outgoing: [FriendItem] = []
}

// MARK: - Core Bookkeeping Enums & Rows (1:1 Cloudflare D1 snake_case)

enum AccountType: String, CaseIterable, Codable {
    case cash = "CASH"
    case wechat = "WECHAT"
    case alipay = "ALIPAY"
    case bankCard = "BANK_CARD"
    case creditCard = "CREDIT_CARD"
    case investment = "INVESTMENT"
    case other = "OTHER"

    var label: String {
        switch self {
        case .cash: return "现金"
        case .wechat: return "微信"
        case .alipay: return "支付宝"
        case .bankCard: return "储蓄卡"
        case .creditCard: return "信用卡"
        case .investment: return "理财账户"
        case .other: return "其他"
        }
    }

    static func from(_ raw: String) -> AccountType {
        AccountType(rawValue: raw) ?? .other
    }
}

enum CategoryKind: String, CaseIterable, Codable {
    case expense = "EXPENSE"
    case income = "INCOME"

    var label: String { self == .expense ? "支出" : "收入" }
}

enum TransactionType: String, CaseIterable, Codable {
    case expense = "EXPENSE"
    case income = "INCOME"
    case transfer = "TRANSFER"

    var label: String {
        switch self {
        case .expense: return "支出"
        case .income: return "收入"
        case .transfer: return "转账"
        }
    }
}

enum RecurringFrequency: String, CaseIterable, Codable {
    case monthly = "MONTHLY"
    case weekly = "WEEKLY"
    case yearly = "YEARLY"
    case installment = "INSTALLMENT"

    var label: String {
        switch self {
        case .monthly: return "每月"
        case .weekly: return "每周"
        case .yearly: return "每年"
        case .installment: return "分期"
        }
    }
}

struct Account: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var name: String
    var type: String
    var balanceCents: Int64
    var creditLimitCents: Int64
    var billingDay: Int
    var repaymentDay: Int
    var iconKey: String
    var colorHex: String
    var includeInNetWorth: Int
    var sortOrder: Int
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case name, type
        case balanceCents = "balance_cents"
        case creditLimitCents = "credit_limit_cents"
        case billingDay = "billing_day"
        case repaymentDay = "repayment_day"
        case iconKey = "icon_key"
        case colorHex = "color_hex"
        case includeInNetWorth = "include_in_net_worth"
        case sortOrder = "sort_order"
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct Category: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var name: String
    var kind: String
    var iconKey: String
    var colorHex: String
    var isSystem: Int
    var isEnabled: Int
    var sortOrder: Int
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var isOtherCategory: Bool {
        let t = name.trimmingCharacters(in: .whitespaces)
        return t == "其他" || t == "其他收入" || t == "其他支出"
    }

    var enabled: Bool { isEnabled != 0 }

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case name, kind
        case iconKey = "icon_key"
        case colorHex = "color_hex"
        case isSystem = "is_system"
        case isEnabled = "is_enabled"
        case sortOrder = "sort_order"
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String = "",
        ledgerId: String = "",
        name: String,
        kind: String = "EXPENSE",
        iconKey: String = "restaurant",
        colorHex: String = "#8B8AF8",
        isSystem: Int = 0,
        isEnabled: Int = 1,
        sortOrder: Int = 0,
        createdBy: String? = nil,
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.ledgerId = ledgerId
        self.name = name
        self.kind = kind
        self.iconKey = iconKey
        self.colorHex = colorHex
        self.isSystem = isSystem
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
        self.createdBy = createdBy
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.ledgerId = (try? c.decode(String.self, forKey: .ledgerId)) ?? ""
        self.name = (try? c.decode(String.self, forKey: .name)) ?? "其他"
        self.kind = (try? c.decode(String.self, forKey: .kind)) ?? "EXPENSE"
        self.iconKey = (try? c.decode(String.self, forKey: .iconKey)) ?? "category"
        self.colorHex = (try? c.decode(String.self, forKey: .colorHex)) ?? "#8B8AF8"
        self.isSystem = (try? c.decode(Int.self, forKey: .isSystem)) ?? 0
        self.isEnabled = (try? c.decode(Int.self, forKey: .isEnabled)) ?? 1
        self.sortOrder = (try? c.decode(Int.self, forKey: .sortOrder)) ?? 0
        self.createdBy = try? c.decodeIfPresent(String.self, forKey: .createdBy)
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

struct LedgerTransaction: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var type: String
    var amountCents: Int64
    var feeCents: Int64
    var categoryId: String?
    var accountId: String
    var targetAccountId: String?
    var occurredAt: Int64
    var note: String
    var recurringRuleId: String?
    var isReimbursable: Int
    var excludeFromStats: Int
    var createdBy: String?
    var updatedBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var txType: TransactionType { TransactionType(rawValue: type) ?? .expense }
    /// 1 = 待报销, 2 = 已报销, 0 = 普通
    var reimbursable: Bool { isReimbursable == 1 }
    var isReimbursed: Bool { isReimbursable == 2 }
    var excluded: Bool { excludeFromStats != 0 }
    var isPendingFutureEntry: Bool { LuminaFormat.ymd(fromMs: occurredAt) > LuminaFormat.todayYmd() }

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case type
        case amountCents = "amount_cents"
        case feeCents = "fee_cents"
        case categoryId = "category_id"
        case accountId = "account_id"
        case targetAccountId = "target_account_id"
        case occurredAt = "occurred_at"
        case note
        case recurringRuleId = "recurring_rule_id"
        case isReimbursable = "is_reimbursable"
        case excludeFromStats = "exclude_from_stats"
        case createdBy = "created_by"
        case updatedBy = "updated_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String,
        ledgerId: String,
        type: String,
        amountCents: Int64,
        feeCents: Int64 = 0,
        categoryId: String? = nil,
        accountId: String,
        targetAccountId: String? = nil,
        occurredAt: Int64,
        note: String = "",
        recurringRuleId: String? = nil,
        isReimbursable: Int = 0,
        excludeFromStats: Int = 0,
        createdBy: String? = nil,
        updatedBy: String? = nil,
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.ledgerId = ledgerId
        self.type = type
        self.amountCents = amountCents
        self.feeCents = feeCents
        self.categoryId = categoryId
        self.accountId = accountId
        self.targetAccountId = targetAccountId
        self.occurredAt = occurredAt
        self.note = note
        self.recurringRuleId = recurringRuleId
        self.isReimbursable = isReimbursable
        self.excludeFromStats = excludeFromStats
        self.createdBy = createdBy
        self.updatedBy = updatedBy
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.ledgerId = (try? c.decode(String.self, forKey: .ledgerId)) ?? ""
        self.type = (try? c.decode(String.self, forKey: .type)) ?? "EXPENSE"
        self.amountCents = (try? c.decode(Int64.self, forKey: .amountCents)) ?? 0
        self.feeCents = (try? c.decode(Int64.self, forKey: .feeCents)) ?? 0
        self.categoryId = try? c.decodeIfPresent(String.self, forKey: .categoryId)
        self.accountId = (try? c.decode(String.self, forKey: .accountId)) ?? ""
        self.targetAccountId = try? c.decodeIfPresent(String.self, forKey: .targetAccountId)
        self.occurredAt = (try? c.decode(Int64.self, forKey: .occurredAt)) ?? Date.nowMs
        self.note = (try? c.decode(String.self, forKey: .note)) ?? ""
        self.recurringRuleId = try? c.decodeIfPresent(String.self, forKey: .recurringRuleId)
        self.isReimbursable = (try? c.decode(Int.self, forKey: .isReimbursable)) ?? 0
        self.excludeFromStats = (try? c.decode(Int.self, forKey: .excludeFromStats)) ?? 0
        self.createdBy = try? c.decodeIfPresent(String.self, forKey: .createdBy)
        self.updatedBy = try? c.decodeIfPresent(String.self, forKey: .updatedBy)
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

struct Budget: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var yearMonth: String
    var categoryId: String?
    var limitCents: Int64
    var alertThreshold: Double
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case yearMonth = "year_month"
        case categoryId = "category_id"
        case limitCents = "limit_cents"
        case alertThreshold = "alert_threshold"
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String,
        ledgerId: String,
        yearMonth: String,
        categoryId: String? = nil,
        limitCents: Int64,
        alertThreshold: Double = 0.8,
        createdBy: String? = nil,
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.ledgerId = ledgerId
        self.yearMonth = yearMonth
        self.categoryId = categoryId
        self.limitCents = limitCents
        self.alertThreshold = alertThreshold
        self.createdBy = createdBy
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.ledgerId = (try? c.decode(String.self, forKey: .ledgerId)) ?? ""
        self.yearMonth = (try? c.decode(String.self, forKey: .yearMonth)) ?? LuminaFormat.currentYm()
        self.categoryId = try? c.decodeIfPresent(String.self, forKey: .categoryId)
        self.limitCents = (try? c.decode(Int64.self, forKey: .limitCents)) ?? 0
        self.alertThreshold = (try? c.decode(Double.self, forKey: .alertThreshold)) ?? 0.8
        self.createdBy = try? c.decodeIfPresent(String.self, forKey: .createdBy)
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

struct RecurringBill: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var title: String
    var type: String
    var amountCents: Int64
    var categoryId: String?
    var accountId: String
    var targetAccountId: String?
    var frequency: String
    var dayOfPeriod: Int
    var shortMonthAdvanceDays: Int
    var customMonths: String
    var customWeekdays: String
    var endDate: String?
    var nextRunAt: Int64
    var totalInstallments: Int
    var completedInstallments: Int
    var autoPost: Int
    var isActive: Int
    var note: String
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var isInstallment: Bool { frequency == "INSTALLMENT" || totalInstallments > 0 }
    var isCompletedInstallment: Bool { totalInstallments > 0 && completedInstallments >= totalInstallments }
    var isExpiredByEndDate: Bool {
        guard let end = endDate?.nilIfBlank else { return false }
        return LuminaFormat.todayYmd() > end
    }

    var scheduleRuleSummary: String {
        var parts: [String] = []
        switch frequency {
        case "WEEKLY":
            let wds = LuminaFormat.parseIntCsv(customWeekdays, min: 1, max: 7)
            if wds.isEmpty || wds.count == 7 {
                parts.append("每天")
            } else {
                let names = wds.map { LuminaFormat.weekdayShort($0) }.joined(separator: "、")
                parts.append("每周 \(names)")
            }
        case "YEARLY":
            let ms = LuminaFormat.parseIntCsv(customMonths, min: 1, max: 12)
            if ms.isEmpty || ms.count == 12 {
                parts.append("每年每月 \(dayOfPeriod)日")
            } else {
                parts.append("每年 \(ms.map(String.init).joined(separator: ","))月 \(dayOfPeriod)日")
            }
        case "INSTALLMENT":
            parts.append("分期 · 每月 \(dayOfPeriod)日")
        default:
            let ms = LuminaFormat.parseIntCsv(customMonths, min: 1, max: 12)
            if ms.isEmpty || ms.count == 12 {
                parts.append("每月 \(dayOfPeriod)日")
            } else {
                parts.append("指定 \(ms.map(String.init).joined(separator: ","))月 \(dayOfPeriod)日")
            }
        }
        if frequency != "WEEKLY" && dayOfPeriod >= 29 && shortMonthAdvanceDays > 0 {
            parts.append("小月提前\(shortMonthAdvanceDays)天")
        }
        if let end = endDate?.nilIfBlank {
            parts.append("至 \(end)")
        } else if !isInstallment {
            parts.append("长期")
        }
        return parts.joined(separator: " · ")
    }

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case title, type
        case amountCents = "amount_cents"
        case categoryId = "category_id"
        case accountId = "account_id"
        case targetAccountId = "target_account_id"
        case frequency
        case dayOfPeriod = "day_of_period"
        case shortMonthAdvanceDays = "short_month_advance_days"
        case customMonths = "custom_months"
        case customWeekdays = "custom_weekdays"
        case endDate = "end_date"
        case nextRunAt = "next_run_at"
        case totalInstallments = "total_installments"
        case completedInstallments = "completed_installments"
        case autoPost = "auto_post"
        case isActive = "is_active"
        case note
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String,
        ledgerId: String,
        title: String,
        type: String,
        amountCents: Int64,
        categoryId: String? = nil,
        accountId: String,
        targetAccountId: String? = nil,
        frequency: String = "MONTHLY",
        dayOfPeriod: Int = 1,
        shortMonthAdvanceDays: Int = 0,
        customMonths: String = "",
        customWeekdays: String = "",
        endDate: String? = nil,
        nextRunAt: Int64 = Date.nowMs,
        totalInstallments: Int = 0,
        completedInstallments: Int = 0,
        autoPost: Int = 1,
        isActive: Int = 1,
        note: String = "",
        createdBy: String? = nil,
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.ledgerId = ledgerId
        self.title = title
        self.type = type
        self.amountCents = amountCents
        self.categoryId = categoryId
        self.accountId = accountId
        self.targetAccountId = targetAccountId
        self.frequency = frequency
        self.dayOfPeriod = dayOfPeriod
        self.shortMonthAdvanceDays = shortMonthAdvanceDays
        self.customMonths = customMonths
        self.customWeekdays = customWeekdays
        self.endDate = endDate
        self.nextRunAt = nextRunAt
        self.totalInstallments = totalInstallments
        self.completedInstallments = completedInstallments
        self.autoPost = autoPost
        self.isActive = isActive
        self.note = note
        self.createdBy = createdBy
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.ledgerId = (try? c.decode(String.self, forKey: .ledgerId)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.type = (try? c.decode(String.self, forKey: .type)) ?? "EXPENSE"
        self.amountCents = (try? c.decode(Int64.self, forKey: .amountCents)) ?? 0
        self.categoryId = try? c.decodeIfPresent(String.self, forKey: .categoryId)
        self.accountId = (try? c.decode(String.self, forKey: .accountId)) ?? ""
        self.targetAccountId = try? c.decodeIfPresent(String.self, forKey: .targetAccountId)
        self.frequency = (try? c.decode(String.self, forKey: .frequency)) ?? "MONTHLY"
        self.dayOfPeriod = (try? c.decode(Int.self, forKey: .dayOfPeriod)) ?? 1
        self.shortMonthAdvanceDays = (try? c.decode(Int.self, forKey: .shortMonthAdvanceDays)) ?? 0
        self.customMonths = (try? c.decode(String.self, forKey: .customMonths)) ?? ""
        self.customWeekdays = (try? c.decode(String.self, forKey: .customWeekdays)) ?? ""
        self.endDate = try? c.decodeIfPresent(String.self, forKey: .endDate)
        self.nextRunAt = (try? c.decode(Int64.self, forKey: .nextRunAt)) ?? Date.nowMs
        self.totalInstallments = (try? c.decode(Int.self, forKey: .totalInstallments)) ?? 0
        self.completedInstallments = (try? c.decode(Int.self, forKey: .completedInstallments)) ?? 0
        self.autoPost = (try? c.decode(Int.self, forKey: .autoPost)) ?? 1
        self.isActive = (try? c.decode(Int.self, forKey: .isActive)) ?? 1
        self.note = (try? c.decode(String.self, forKey: .note)) ?? ""
        self.createdBy = try? c.decodeIfPresent(String.self, forKey: .createdBy)
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

// MARK: - Apps Hub Models (Assets, Savings, Anniversaries, Memos, Expiry, Timeline, Todos)

struct AssetExtraItem: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var amountCents: Int64
    var date: String

    enum CodingKeys: String, CodingKey {
        case name
        case amountCents = "amount_cents"
        case date
    }

    init(name: String, amountCents: Int64, date: String = LuminaFormat.todayYmd()) {
        self.id = UUID().uuidString
        self.name = name
        self.amountCents = amountCents
        self.date = date
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID().uuidString
        self.name = (try? c.decode(String.self, forKey: .name)) ?? "附加费用"
        self.amountCents = (try? c.decode(Int64.self, forKey: .amountCents)) ?? 0
        self.date = (try? c.decode(String.self, forKey: .date)) ?? ""
    }
}

struct OwnedAsset: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var ownerTag: String
    var name: String
    var category: String
    var priceCents: Int64
    var purchaseDate: String
    var expiryDate: String?
    var status: String // IN_USE | IDLE | RETIRED
    var extrasJson: String
    var imageBase64: String?
    var note: String
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var extras: [AssetExtraItem] {
        guard let data = extrasJson.data(using: .utf8),
              let arr = try? JSONDecoder().decode([AssetExtraItem].self, from: data) else { return [] }
        return arr
    }

    var totalValueCents: Int64 {
        priceCents + extras.reduce(Int64(0)) { $0 + $1.amountCents }
    }

    var daysOwned: Int {
        let endStr = (status == "RETIRED" && !(expiryDate ?? "").isEmpty) ? (expiryDate ?? LuminaFormat.todayYmd()) : LuminaFormat.todayYmd()
        return max(1, LuminaFormat.daysBetween(startYmd: purchaseDate, endYmd: endStr) + 1)
    }

    var dailyYuan: Double {
        (Double(totalValueCents) / 100.0) / Double(daysOwned)
    }

    static func encodeExtras(_ list: [AssetExtraItem]) -> String {
        guard let data = try? JSONEncoder().encode(list), let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case ownerTag = "owner_tag"
        case name, category
        case priceCents = "price_cents"
        case purchaseDate = "purchase_date"
        case expiryDate = "expiry_date"
        case status
        case extrasJson = "extras_json"
        case imageBase64 = "image_base64"
        case note
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct AnniversaryItem: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var title: String
    var category: String
    var isLunar: Int
    var year: Int
    var month: Int
    var day: Int
    var isLeapMonth: Int
    var repeatYearly: Int
    var isPinned: Int
    var colorHex: String
    var note: String
    var reminderAt: Int64?
    var remindDaysBefore: Int
    var remindHoursBefore: Int
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title, category
        case isLunar = "is_lunar"
        case year, month, day
        case isLeapMonth = "is_leap_month"
        case repeatYearly = "repeat_yearly"
        case isPinned = "is_pinned"
        case colorHex = "color_hex"
        case note
        case reminderAt = "reminder_at"
        case remindDaysBefore = "remind_days_before"
        case remindHoursBefore = "remind_hours_before"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String,
        userId: String,
        title: String,
        category: String = "生日",
        isLunar: Int = 0,
        year: Int,
        month: Int,
        day: Int,
        isLeapMonth: Int = 0,
        repeatYearly: Int = 1,
        isPinned: Int = 0,
        colorHex: String = "#EC6C99",
        note: String = "",
        reminderAt: Int64? = nil,
        remindDaysBefore: Int = 0,
        remindHoursBefore: Int = 0,
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.userId = userId
        self.title = title
        self.category = category
        self.isLunar = isLunar
        self.year = year
        self.month = month
        self.day = day
        self.isLeapMonth = isLeapMonth
        self.repeatYearly = repeatYearly
        self.isPinned = isPinned
        self.colorHex = colorHex
        self.note = note
        self.reminderAt = reminderAt
        self.remindDaysBefore = max(0, remindDaysBefore)
        self.remindHoursBefore = min(23, max(0, remindHoursBefore))
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.userId = (try? c.decode(String.self, forKey: .userId)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.category = (try? c.decode(String.self, forKey: .category)) ?? "生日"
        self.isLunar = (try? c.decode(Int.self, forKey: .isLunar)) ?? 0
        self.year = (try? c.decode(Int.self, forKey: .year)) ?? Calendar.current.component(.year, from: Date())
        self.month = (try? c.decode(Int.self, forKey: .month)) ?? 1
        self.day = (try? c.decode(Int.self, forKey: .day)) ?? 1
        self.isLeapMonth = (try? c.decode(Int.self, forKey: .isLeapMonth)) ?? 0
        self.repeatYearly = (try? c.decode(Int.self, forKey: .repeatYearly)) ?? 1
        self.isPinned = (try? c.decode(Int.self, forKey: .isPinned)) ?? 0
        self.colorHex = (try? c.decode(String.self, forKey: .colorHex)) ?? "#EC6C99"
        self.note = (try? c.decode(String.self, forKey: .note)) ?? ""
        self.reminderAt = try? c.decodeIfPresent(Int64.self, forKey: .reminderAt)
        self.remindDaysBefore = max(0, (try? c.decode(Int.self, forKey: .remindDaysBefore)) ?? 0)
        self.remindHoursBefore = min(23, max(0, (try? c.decode(Int.self, forKey: .remindHoursBefore)) ?? 0))
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

struct MemoItem: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var title: String
    var content: String
    var tag: String
    var colorHex: String
    var isPinned: Int
    var reminderAt: Int64?
    var linkedTxId: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title, content, tag
        case colorHex = "color_hex"
        case isPinned = "is_pinned"
        case reminderAt = "reminder_at"
        case linkedTxId = "linked_tx_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String,
        userId: String,
        title: String = "",
        content: String = "",
        tag: String = "随记",
        colorHex: String = "#FFFDF8",
        isPinned: Int = 0,
        reminderAt: Int64? = nil,
        linkedTxId: String? = nil,
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.userId = userId
        self.title = title
        self.content = content
        self.tag = tag
        self.colorHex = colorHex
        self.isPinned = isPinned
        self.reminderAt = reminderAt
        self.linkedTxId = linkedTxId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.userId = (try? c.decode(String.self, forKey: .userId)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.content = (try? c.decode(String.self, forKey: .content)) ?? ""
        self.tag = (try? c.decode(String.self, forKey: .tag)) ?? "随记"
        self.colorHex = (try? c.decode(String.self, forKey: .colorHex)) ?? "#FFFDF8"
        self.isPinned = (try? c.decode(Int.self, forKey: .isPinned)) ?? 0
        self.reminderAt = try? c.decodeIfPresent(Int64.self, forKey: .reminderAt)
        self.linkedTxId = try? c.decodeIfPresent(String.self, forKey: .linkedTxId)
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

struct AppModuleReminderConfig: Codable, Equatable {
    var recurringBillEnabled: Bool = true
    var recurringDaysBefore: Int = 1
    var budgetAlertEnabled: Bool = true
    var reimburseWeeklyEnabled: Bool = true
    var expiryEnabled: Bool = true
    var expiryDaysBefore: Int = 3
    var savingsWeeklyEnabled: Bool = true
    var timelineTodoEnabled: Bool = true
    var assetAnniversaryEnabled: Bool = true
    var goodItemRestockEnabled: Bool = false
}

struct SavingsPlan: Codable, Equatable, Identifiable {
    var id: String
    var ledgerId: String
    var name: String
    var targetCents: Int64
    var defaultLocation: String
    var targetDate: String?
    var autoDepositEnabled: Int
    var depositFrequency: String
    var depositAmountCents: Int64
    var depositDayOfPeriod: Int
    var nextDepositAt: Int64
    var colorHex: String
    var iconKey: String
    var note: String
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case ledgerId = "ledger_id"
        case name
        case targetCents = "target_cents"
        case defaultLocation = "default_location"
        case targetDate = "target_date"
        case autoDepositEnabled = "auto_deposit_enabled"
        case depositFrequency = "deposit_frequency"
        case depositAmountCents = "deposit_amount_cents"
        case depositDayOfPeriod = "deposit_day_of_period"
        case nextDepositAt = "next_deposit_at"
        case colorHex = "color_hex"
        case iconKey = "icon_key"
        case note
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct SavingsRecord: Codable, Equatable, Identifiable {
    var id: String
    var planId: String
    var ledgerId: String
    var type: String // DEPOSIT | WITHDRAW
    var amountCents: Int64
    var locationName: String
    var occurredAt: Int64
    var isAuto: Int
    var note: String
    var createdBy: String?
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case id
        case planId = "plan_id"
        case ledgerId = "ledger_id"
        case type
        case amountCents = "amount_cents"
        case locationName = "location_name"
        case occurredAt = "occurred_at"
        case isAuto = "is_auto"
        case note
        case createdBy = "created_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct ExpiryItem: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var name: String
    var itemType: String // MEMBERSHIP | PRODUCT
    var category: String
    var startDate: String
    var durationValue: Int
    var durationUnit: String // DAYS | MONTHS | YEARS | CUSTOM
    var expireDate: String
    var priceCents: Int64
    var colorHex: String
    var note: String
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var daysRemaining: Int {
        LuminaFormat.daysBetween(startYmd: LuminaFormat.todayYmd(), endYmd: expireDate)
    }

    var totalDurationDays: Int {
        max(1, LuminaFormat.daysBetween(startYmd: startDate, endYmd: expireDate))
    }

    var remainingProgress: Double {
        min(1.0, max(0.0, Double(daysRemaining) / Double(totalDurationDays)))
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case name
        case itemType = "item_type"
        case category
        case startDate = "start_date"
        case durationValue = "duration_value"
        case durationUnit = "duration_unit"
        case expireDate = "expire_date"
        case priceCents = "price_cents"
        case colorHex = "color_hex"
        case note
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct TimelineEvent: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var title: String
    var eventDate: String
    var startTime: String
    var endTime: String?
    var durationSeconds: Int64
    var category: String
    var iconKey: String
    var colorHex: String
    var repeatRule: String
    var note: String
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var computedDurationSeconds: Int64 {
        if durationSeconds > 0 { return durationSeconds }
        guard let end = endTime, !end.isEmpty else { return 0 }
        let s = startTime.split(separator: ":").compactMap { Int($0) }
        let e = end.split(separator: ":").compactMap { Int($0) }
        guard s.count >= 2, e.count >= 2 else { return 0 }
        let sMin = s[0] * 60 + s[1]
        let eMin = e[0] * 60 + e[1]
        let diff = eMin >= sMin ? (eMin - sMin) : (24 * 60 - sMin + eMin)
        return Int64(diff * 60)
    }

    var formattedDuration: String? {
        let sec = computedDurationSeconds
        guard sec > 0 else { return nil }
        let h = sec / 3600
        let m = (sec % 3600) / 60
        let s = sec % 60
        return String(format: "时长 %02d:%02d:%02d", h, m, s)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title
        case eventDate = "event_date"
        case startTime = "start_time"
        case endTime = "end_time"
        case durationSeconds = "duration_seconds"
        case category
        case iconKey = "icon_key"
        case colorHex = "color_hex"
        case repeatRule = "repeat_rule"
        case note
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct TodoSubtask: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var title: String
    var done: Bool

    enum CodingKeys: String, CodingKey {
        case title, done
    }

    init(title: String, done: Bool = false) {
        self.id = UUID().uuidString
        self.title = title
        self.done = done
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID().uuidString
        self.title = (try? c.decode(String.self, forKey: .title)) ?? ""
        self.done = (try? c.decode(Bool.self, forKey: .done)) ?? false
    }
}

struct TodoTask: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var title: String
    var category: String
    var dueDate: String?
    var dueTime: String?
    var repeatLabel: String
    var subtasksJson: String
    var isCompleted: Int
    var completedAt: Int64?
    var colorHex: String
    var note: String
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var completed: Bool { isCompleted == 1 }

    var subtasks: [TodoSubtask] {
        guard let data = subtasksJson.data(using: .utf8),
              let list = try? JSONDecoder().decode([TodoSubtask].self, from: data) else { return [] }
        return list.filter { !$0.title.isEmpty }
    }

    var daysUntilDue: Int? {
        guard let due = dueDate, !due.isEmpty else { return nil }
        return LuminaFormat.daysBetween(startYmd: LuminaFormat.todayYmd(), endYmd: due)
    }

    static func encodeSubtasks(_ list: [TodoSubtask]) -> String {
        guard let data = try? JSONEncoder().encode(list), let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title, category
        case dueDate = "due_date"
        case dueTime = "due_time"
        case repeatLabel = "repeat_label"
        case subtasksJson = "subtasks_json"
        case isCompleted = "is_completed"
        case completedAt = "completed_at"
        case colorHex = "color_hex"
        case note
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }
}

struct GoodItem: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var name: String
    var brand: String
    var channel: String
    var shop: String
    var priceCents: Int64
    var category: String
    var quantity: Int
    var rating: Int
    var note: String
    var lastPurchasedAt: String?
    var repurchaseCount: Int
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var totalPriceCents: Int64 { priceCents * Int64(max(1, quantity)) }

    var effectiveLastPurchaseDate: String {
        if let lp = lastPurchasedAt?.trimmingCharacters(in: .whitespaces), !lp.isEmpty {
            return lp
        }
        return LuminaFormat.ymd(fromMs: createdAt)
    }

    var daysSinceLastPurchase: Int {
        max(0, LuminaFormat.daysBetween(startYmd: effectiveLastPurchaseDate, endYmd: LuminaFormat.todayYmd()))
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case name, brand, channel, shop
        case priceCents = "price_cents"
        case category, quantity, rating, note
        case lastPurchasedAt = "last_purchased_at"
        case repurchaseCount = "repurchase_count"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String = "",
        userId: String = "",
        name: String,
        brand: String = "",
        channel: String = "淘宝",
        shop: String = "",
        priceCents: Int64 = 0,
        category: String = "日用",
        quantity: Int = 1,
        rating: Int = 5,
        note: String = "",
        lastPurchasedAt: String? = nil,
        repurchaseCount: Int = 0,
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.userId = userId
        self.name = name
        self.brand = brand
        self.channel = channel
        self.shop = shop
        self.priceCents = priceCents
        self.category = category
        self.quantity = max(1, quantity)
        self.rating = min(5, max(1, rating))
        self.note = note
        self.lastPurchasedAt = lastPurchasedAt
        self.repurchaseCount = max(0, repurchaseCount)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.userId = (try? c.decode(String.self, forKey: .userId)) ?? ""
        self.name = (try? c.decode(String.self, forKey: .name)) ?? ""
        self.brand = (try? c.decode(String.self, forKey: .brand)) ?? ""
        self.channel = (try? c.decode(String.self, forKey: .channel)) ?? "淘宝"
        self.shop = (try? c.decode(String.self, forKey: .shop)) ?? ""
        self.priceCents = (try? c.decode(Int64.self, forKey: .priceCents)) ?? 0
        self.category = (try? c.decode(String.self, forKey: .category)) ?? "日用"
        self.quantity = max(1, (try? c.decode(Int.self, forKey: .quantity)) ?? 1)
        self.rating = min(5, max(1, (try? c.decode(Int.self, forKey: .rating)) ?? 5))
        self.note = (try? c.decode(String.self, forKey: .note)) ?? ""
        self.lastPurchasedAt = try? c.decodeIfPresent(String.self, forKey: .lastPurchasedAt)
        self.repurchaseCount = max(0, (try? c.decode(Int.self, forKey: .repurchaseCount)) ?? 0)
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

enum RecycleItemKind: String, CaseIterable, Identifiable {
    case transaction = "账单"
    case memo = "备忘录"
    case anniversary = "纪念日"
    case asset = "资产"

    var id: String { rawValue }
    var label: String { rawValue }
}

struct RecycleBinEntry: Equatable, Identifiable {
    var kind: RecycleItemKind
    var id: String
    var title: String
    var subtitle: String
    var amountText: String?
    var deletedAt: Int64
    var daysRemaining: Int
}

struct SavingsMilestoneEvent: Equatable, Identifiable {
    let id = UUID()
    let planName: String
    let milestonePercent: Int // 50 or 100
}

enum ReimburseReportFormatter {
    struct Row {
        var dateText: String
        var category: String
        var note: String
        var amountCents: Int64
    }

    static func extractAmountCents(from text: String) -> Int64 {
        let pattern = "[¥￥]\\s*([0-9,]+(?:\\.[0-9]{1,2})?)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 2 else { return 0 }
        let raw = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: "")
        guard let val = Double(raw) else { return 0 }
        return max(0, Int64((val * 100.0).rounded()))
    }

    static func buildRows(
        pendingMemos: [MemoItem],
        transactions: [LedgerTransaction],
        categories: [Category]
    ) -> [Row] {
        let catMap = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        let txMap = Dictionary(uniqueKeysWithValues: transactions.map { ($0.id, $0) })
        var usedTxIds = Set<String>()
        var rows: [Row] = []

        for memo in pendingMemos {
            if let tid = memo.linkedTxId, let tx = txMap[tid], tx.deletedAt == nil {
                usedTxIds.insert(tx.id)
                let catName = tx.categoryId.flatMap { catMap[$0]?.name } ?? tx.txType.label
                let fallbackNote = memo.title.replacingOccurrences(of: "待报销 · ", with: "").trimmingCharacters(in: .whitespaces)
                rows.append(Row(
                    dateText: LuminaFormat.ymd(fromMs: tx.occurredAt).replacingOccurrences(of: "-", with: "."),
                    category: catName,
                    note: tx.note.isEmpty ? (fallbackNote.isEmpty ? "无备注" : fallbackNote) : tx.note,
                    amountCents: tx.amountCents
                ))
            } else {
                let lines = memo.content.components(separatedBy: .newlines)
                let catLine = lines.first(where: { $0.hasPrefix("分类：") })?.replacingOccurrences(of: "分类：", with: "").trimmingCharacters(in: .whitespaces) ?? ""
                let dateRaw = (lines.first(where: { $0.hasPrefix("日期：") }) ?? lines.first(where: { $0.hasPrefix("时间：") }))?
                    .replacingOccurrences(of: "日期：", with: "")
                    .replacingOccurrences(of: "时间：", with: "")
                    .trimmingCharacters(in: .whitespaces) ?? ""
                let noteLine = lines.first(where: { $0.hasPrefix("备注：") })?.replacingOccurrences(of: "备注：", with: "").trimmingCharacters(in: .whitespaces) ?? ""
                let amt = extractAmountCents(from: "\(memo.title)\n\(memo.content)")
                let fallbackNote = memo.title.replacingOccurrences(of: "待报销 · ", with: "").trimmingCharacters(in: .whitespaces)
                rows.append(Row(
                    dateText: dateRaw.isEmpty ? LuminaFormat.ymd(fromMs: memo.createdAt).replacingOccurrences(of: "-", with: ".") : String(dateRaw.prefix(10)),
                    category: catLine.isEmpty ? "待报销" : catLine,
                    note: noteLine.isEmpty ? (fallbackNote.isEmpty ? "无备注" : fallbackNote) : noteLine,
                    amountCents: amt
                ))
            }
        }

        let extraTxs = transactions
            .filter { $0.deletedAt == nil && $0.reimbursable && !$0.isReimbursed && !usedTxIds.contains($0.id) }
            .sorted { $0.occurredAt > $1.occurredAt }
        for tx in extraTxs {
            let catName = tx.categoryId.flatMap { catMap[$0]?.name } ?? tx.txType.label
            rows.append(Row(
                dateText: LuminaFormat.ymd(fromMs: tx.occurredAt).replacingOccurrences(of: "-", with: "."),
                category: catName,
                note: tx.note.isEmpty ? "无备注" : tx.note,
                amountCents: tx.amountCents
            ))
        }
        return rows
    }

    static func formatTxt(rows: [Row], nowMs: Int64 = Date.nowMs) -> String {
        let totalCents = rows.reduce(Int64(0)) { $0 + $1.amountCents }
        let exportTime = LuminaFormat.reminderDateTime(fromMs: nowMs)
        let dDouble = "════════════════════════════════════════"
        let dSingle = "────────────────────────────────────────"
        var out: [String] = [
            dDouble,
            "            Heynote 待报销汇总清单",
            dDouble,
            "导出时间：\(exportTime)",
            "待报销数：\(rows.count) 笔",
            "报销合计：\(LuminaFormat.yuanSpaced(totalCents))",
            dSingle
        ]
        if rows.isEmpty {
            out.append("当前暂无待报销项目")
        } else {
            for (idx, row) in rows.enumerated() {
                let no = String(format: "%02d", idx + 1)
                let amtText = row.amountCents > 0 ? LuminaFormat.yuanSpaced(row.amountCents) : "待填写金额"
                out.append("[\(no)] \(row.dateText)  |  \(row.category)  |  \(amtText)")
                if !row.note.isEmpty {
                    out.append("     备注：\(row.note)")
                }
                if idx < rows.count - 1 {
                    out.append("     - - - - - - - - - - - - - - - - - -")
                }
            }
        }
        out.append(dSingle)
        out.append("合    计：共 \(rows.count) 笔 · \(LuminaFormat.yuanSpaced(totalCents))")
        out.append(dDouble)
        out.append("由 Heynote 随手一记生成")
        return out.joined(separator: "\n")
    }
}

struct CustomDateReminder: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var note: String
    var triggerAtMillis: Int64
    var enabled: Bool = true
}

// MARK: - App Hub Layout Config (Cloud-Synced Pinned & Hidden Preferences)

enum AppHubModuleId: String, CaseIterable, Codable, Identifiable, Hashable {
    case assets = "assets"
    case savings = "savings"
    case anniversaries = "anniversaries"
    case memos = "memos"
    case expiry = "expiry"
    case timeline = "timeline"
    case goodItems = "goodItems"
    case counting = "counting"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .assets: return "我的资产"
        case .savings: return "存钱计划"
        case .anniversaries: return "纪念日"
        case .memos: return "备忘录"
        case .expiry: return "会员与保质期"
        case .timeline: return "时间线"
        case .goodItems: return "好物清单"
        case .counting: return "轻松计数"
        }
    }

    var symbol: String {
        switch self {
        case .assets: return "laptopcomputer"
        case .savings: return "banknote"
        case .anniversaries: return "birthday.cake"
        case .memos: return "note.text"
        case .expiry: return "crown"
        case .timeline: return "clock.arrow.circlepath"
        case .goodItems: return "sparkles"
        case .counting: return "plus.forwardslash.minus"
        }
    }

    var accentHex: String {
        switch self {
        case .assets: return "#5A8BE8"
        case .savings: return "#2FA37E"
        case .anniversaries: return "#DC6E94"
        case .memos: return "#D49046"
        case .expiry: return "#7D6EE7"
        case .timeline: return "#2F9EB2"
        case .goodItems: return "#D97559"
        case .counting: return "#6D9C3B"
        }
    }

    var iconBgHex: String {
        switch self {
        case .assets: return "#E7F1FF"
        case .savings: return "#E4F6EE"
        case .anniversaries: return "#FDEBF1"
        case .memos: return "#FEF3DC"
        case .expiry: return "#EEEAFE"
        case .timeline: return "#E3F5F8"
        case .goodItems: return "#FDECE6"
        case .counting: return "#ECF6E1"
        }
    }
}

struct AppHubLayoutConfig: Codable, Equatable {
    var pinnedIds: [String] = []
    var hiddenIds: [String] = []
    var updatedAt: Int64 = 0

    func isPinned(_ module: AppHubModuleId) -> Bool {
        pinnedIds.contains(module.rawValue) && !hiddenIds.contains(module.rawValue)
    }

    func isHidden(_ module: AppHubModuleId) -> Bool {
        hiddenIds.contains(module.rawValue)
    }

    var orderedVisibleModules: [AppHubModuleId] {
        let hiddenSet = Set(hiddenIds)
        var result: [AppHubModuleId] = []
        for raw in pinnedIds {
            if let m = AppHubModuleId(rawValue: raw), !hiddenSet.contains(raw), !result.contains(m) {
                result.append(m)
            }
        }
        for m in AppHubModuleId.allCases {
            if !hiddenSet.contains(m.rawValue), !result.contains(m) {
                result.append(m)
            }
        }
        return result
    }

    var hiddenModules: [AppHubModuleId] {
        let hiddenSet = Set(hiddenIds)
        return AppHubModuleId.allCases.filter { hiddenSet.contains($0.rawValue) }
    }

    func encodedJson() -> String {
        guard let data = try? JSONEncoder().encode(self),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }

    static func decode(from json: String) -> AppHubLayoutConfig? {
        guard let data = json.data(using: .utf8),
              let cfg = try? JSONDecoder().decode(AppHubLayoutConfig.self, from: data) else { return nil }
        return cfg
    }
}

struct CloudAppHubConfig: Codable, Equatable {
    var userId: String?
    var appHubLayoutJson: String
    var updatedAt: Int64

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case appHubLayoutJson = "app_hub_layout_json"
        case updatedAt = "updated_at"
    }
}

// MARK: - 轻松计数（支持计分 / 计费 / 纯计数三模式 + 云端自定义模板库）

enum CountingMode: String, CaseIterable, Codable, Identifiable {
    case score = "SCORE"
    case currency = "CURRENCY"
    case count = "COUNT"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .score: return "计分模式"
        case .currency: return "计费模式"
        case .count: return "纯计数"
        }
    }

    var shortLabel: String {
        switch self {
        case .score: return "计分"
        case .currency: return "计费"
        case .count: return "纯计数"
        }
    }

    var unitName: String {
        switch self {
        case .score: return "分"
        case .currency: return "元"
        case .count: return "次"
        }
    }

    static func from(_ raw: String?) -> CountingMode {
        switch raw?.uppercased() {
        case "SCORE": return .score
        case "COUNT": return .count
        default: return .currency
        }
    }

    static func formatScore(_ scaled: Int64, showPlus: Bool = false) -> String {
        let sign = scaled < 0 ? "-" : (showPlus && scaled > 0 ? "+" : "")
        let absVal = Double(abs(scaled)) / 100.0
        if abs(absVal.rounded() - absVal) < 0.001 {
            return String(format: "%@%.0f分", sign, absVal)
        }
        if abs((absVal * 10).rounded() - absVal * 10) < 0.001 {
            return String(format: "%@%.1f分", sign, absVal)
        }
        return String(format: "%@%.2f分", sign, absVal)
    }

    static func formatSignedInput(_ scaled: Int64) -> String {
        if scaled == 0 { return "" }
        let sign = scaled < 0 ? "-" : ""
        let absVal = Double(abs(scaled)) / 100.0
        if abs(absVal.rounded() - absVal) < 0.001 {
            return String(format: "%@%.0f", sign, absVal)
        }
        return String(format: "%@%.2f", sign, absVal).replacingOccurrences(of: "\\.?0+$", with: "", options: .regularExpression)
    }

    func formatValue(_ scaled: Int64, hidden: Bool = false, showPlusForScore: Bool = false) -> String {
        switch self {
        case .score:
            return Self.formatScore(scaled, showPlus: showPlusForScore)
        case .currency:
            return LuminaFormat.yuan(scaled, hidden: hidden)
        case .count:
            return "纯计数"
        }
    }
}

struct CountingItem: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    /// CURRENCY: 单价(分); SCORE: 权重分值×100(支持负数，如 -300 = -3分); COUNT: 0
    var unitPriceCents: Int64
    var quantity: Int
    var category: String

    var subtotalCents: Int64 {
        unitPriceCents * Int64(max(0, quantity))
    }

    init(id: String, name: String, unitPriceCents: Int64, quantity: Int, category: String = "") {
        self.id = id
        self.name = name
        self.unitPriceCents = unitPriceCents
        self.quantity = quantity
        self.category = category
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(String.self, forKey: .id)) ?? LuminaFormat.genId("ci")
        self.name = (try? c.decode(String.self, forKey: .name)) ?? ""
        self.unitPriceCents = (try? c.decode(Int64.self, forKey: .unitPriceCents)) ?? 0
        self.quantity = (try? c.decode(Int.self, forKey: .quantity)) ?? 0
        self.category = (try? c.decode(String.self, forKey: .category)) ?? ""
    }
}

struct CountingParticipant: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var userId: String?
    var updatedAt: Int64
    var items: [CountingItem]

    var totalQuantity: Int {
        items.reduce(0) { $0 + max(0, $1.quantity) }
    }

    var totalCents: Int64 {
        items.reduce(Int64(0)) { $0 + $1.subtotalCents }
    }

    init(id: String, name: String, userId: String? = nil, updatedAt: Int64 = Date.nowMs, items: [CountingItem] = []) {
        self.id = id
        self.name = name
        self.userId = userId
        self.updatedAt = updatedAt
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(String.self, forKey: .id)) ?? LuminaFormat.genId("cp")
        self.name = (try? c.decode(String.self, forKey: .name)) ?? "成员"
        self.userId = try? c.decodeIfPresent(String.self, forKey: .userId)
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? 0
        self.items = (try? c.decode([CountingItem].self, forKey: .items)) ?? []
    }
}

struct CountingPreset: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    /// CURRENCY: 单价(分); SCORE: 权重分值×100(支持负数); COUNT: 0
    var unitPriceCents: Int64
    var colorHex: String
    var category: String

    init(id: String, name: String, unitPriceCents: Int64, colorHex: String, category: String = "") {
        self.id = id
        self.name = name
        self.unitPriceCents = unitPriceCents
        self.colorHex = colorHex
        self.category = category
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(String.self, forKey: .id)) ?? LuminaFormat.genId("pr")
        self.name = (try? c.decode(String.self, forKey: .name)) ?? ""
        self.unitPriceCents = (try? c.decode(Int64.self, forKey: .unitPriceCents)) ?? 0
        self.colorHex = (try? c.decode(String.self, forKey: .colorHex)) ?? "#6D9C3B"
        self.category = (try? c.decode(String.self, forKey: .category)) ?? ""
    }
}

struct CountingTemplate: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var name: String
    var mode: String
    var defaultPeople: Int
    var costPerPersonCents: Int64
    var itemsJson: String
    var sortOrder: Int
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var modeEnum: CountingMode { CountingMode.from(mode) }

    var items: [CountingPreset] {
        guard let data = itemsJson.data(using: .utf8),
              let list = try? JSONDecoder().decode([CountingPreset].self, from: data) else {
            return []
        }
        return list
    }

    var categories: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for it in items {
            let clean = it.category.trimmingCharacters(in: .whitespaces)
            if !clean.isEmpty && seen.insert(clean).inserted {
                out.append(clean)
            }
        }
        return out
    }

    var isBuiltIn: Bool {
        Self.builtInIds.contains(id)
    }

    static let builtInIds: Set<String> = Set(builtInDefaults.map { $0.id })

    static let builtInDefaults: [CountingTemplate] = [
        CountingTemplate(
            id: "tpl_doudizhu",
            name: "斗地主计分",
            mode: "SCORE",
            defaultPeople: 3,
            itemsJson: CountingSession.encodePresets([
                CountingPreset(id: "pr_ddz_lw", name: "地主胜", unitPriceCents: 600, colorHex: "#DC6E94", category: "地主"),
                CountingPreset(id: "pr_ddz_ll", name: "地主负", unitPriceCents: -600, colorHex: "#64748B", category: "地主"),
                CountingPreset(id: "pr_ddz_fw", name: "农民胜", unitPriceCents: 300, colorHex: "#6D9C3B", category: "农民"),
                CountingPreset(id: "pr_ddz_fl", name: "农民负", unitPriceCents: -300, colorHex: "#D97559", category: "农民"),
                CountingPreset(id: "pr_ddz_bm", name: "炸弹加分", unitPriceCents: 600, colorHex: "#7D6EE7", category: "加倍")
            ]),
            sortOrder: 1
        ),
        CountingTemplate(
            id: "tpl_game_score",
            name: "游戏通用计分",
            mode: "SCORE",
            defaultPeople: 2,
            itemsJson: CountingSession.encodePresets([
                CountingPreset(id: "pr_gm_p1", name: "加1分", unitPriceCents: 100, colorHex: "#6D9C3B", category: "加分"),
                CountingPreset(id: "pr_gm_p5", name: "加5分", unitPriceCents: 500, colorHex: "#5A8BE8", category: "加分"),
                CountingPreset(id: "pr_gm_p10", name: "加10分", unitPriceCents: 1000, colorHex: "#7D6EE7", category: "加分"),
                CountingPreset(id: "pr_gm_m1", name: "扣1分", unitPriceCents: -100, colorHex: "#D97559", category: "扣分"),
                CountingPreset(id: "pr_gm_m5", name: "扣5分", unitPriceCents: -500, colorHex: "#DC6E94", category: "扣分")
            ]),
            sortOrder: 2
        ),
        CountingTemplate(
            id: "tpl_mahjong",
            name: "麻将 / 桌游计分",
            mode: "SCORE",
            defaultPeople: 4,
            itemsJson: CountingSession.encodePresets([
                CountingPreset(id: "pr_mj_zm", name: "自摸", unitPriceCents: 600, colorHex: "#DC6E94", category: "胡牌"),
                CountingPreset(id: "pr_mj_jp", name: "接炮", unitPriceCents: 400, colorHex: "#6D9C3B", category: "胡牌"),
                CountingPreset(id: "pr_mj_dp", name: "点炮", unitPriceCents: -400, colorHex: "#D97559", category: "扣分"),
                CountingPreset(id: "pr_mj_gg", name: "杠分", unitPriceCents: 200, colorHex: "#5A8BE8", category: "加分")
            ]),
            sortOrder: 3
        ),
        CountingTemplate(
            id: "tpl_sports",
            name: "球赛 / 运动计分",
            mode: "SCORE",
            defaultPeople: 2,
            itemsJson: CountingSession.encodePresets([
                CountingPreset(id: "pr_sp_1", name: "得分+1", unitPriceCents: 100, colorHex: "#2FA37E", category: "得分"),
                CountingPreset(id: "pr_sp_2", name: "两分+2", unitPriceCents: 200, colorHex: "#5A8BE8", category: "得分"),
                CountingPreset(id: "pr_sp_3", name: "三分+3", unitPriceCents: 300, colorHex: "#7D6EE7", category: "得分"),
                CountingPreset(id: "pr_sp_f", name: "失误-1", unitPriceCents: -100, colorHex: "#DC6E94", category: "扣分")
            ]),
            sortOrder: 4
        ),
        CountingTemplate(
            id: "tpl_buffet",
            name: "自助餐回本",
            mode: "CURRENCY",
            defaultPeople: 2,
            costPerPersonCents: 12800,
            itemsJson: CountingSession.encodePresets([
                CountingPreset(id: "pr_bf_beef", name: "和牛/肥牛", unitPriceCents: 3800, colorHex: "#DC6E94", category: "肉类"),
                CountingPreset(id: "pr_bf_lamb", name: "烤羊排", unitPriceCents: 2800, colorHex: "#D97559", category: "肉类"),
                CountingPreset(id: "pr_bf_salmon", name: "三文鱼刺身", unitPriceCents: 4500, colorHex: "#5A8BE8", category: "海鲜"),
                CountingPreset(id: "pr_bf_shrimp", name: "大虾/扇贝", unitPriceCents: 3200, colorHex: "#2F9EB2", category: "海鲜"),
                CountingPreset(id: "pr_bf_ice", name: "冰淇淋/甜品", unitPriceCents: 2800, colorHex: "#D49046", category: "甜品饮品"),
                CountingPreset(id: "pr_bf_drink", name: "饮品/鲜榨", unitPriceCents: 1800, colorHex: "#6D9C3B", category: "甜品饮品")
            ]),
            sortOrder: 5
        ),
        CountingTemplate(
            id: "tpl_sushi",
            name: "回转寿司 / 盘价",
            mode: "CURRENCY",
            defaultPeople: 2,
            itemsJson: CountingSession.encodePresets([
                CountingPreset(id: "pr_sushi_y", name: "黄盘", unitPriceCents: 800, colorHex: "#D49046", category: "盘价"),
                CountingPreset(id: "pr_sushi_r", name: "红盘", unitPriceCents: 1200, colorHex: "#DC6E94", category: "盘价"),
                CountingPreset(id: "pr_sushi_b", name: "蓝盘", unitPriceCents: 1800, colorHex: "#5A8BE8", category: "盘价"),
                CountingPreset(id: "pr_sushi_g", name: "金盘", unitPriceCents: 2800, colorHex: "#7D6EE7", category: "盘价")
            ]),
            sortOrder: 6
        ),
        CountingTemplate(
            id: "tpl_bbq",
            name: "门店点单 / 烧烤",
            mode: "CURRENCY",
            defaultPeople: 2,
            itemsJson: CountingSession.encodePresets([
                CountingPreset(id: "pr_bbq_v", name: "素串", unitPriceCents: 300, colorHex: "#2FA37E", category: "菜品"),
                CountingPreset(id: "pr_bbq_m", name: "肉串", unitPriceCents: 500, colorHex: "#D97559", category: "菜品"),
                CountingPreset(id: "pr_bbq_s", name: "招牌海鲜", unitPriceCents: 1000, colorHex: "#5A8BE8", category: "菜品"),
                CountingPreset(id: "pr_bbq_d", name: "饮品", unitPriceCents: 800, colorHex: "#D49046", category: "饮品")
            ]),
            sortOrder: 7
        ),
        CountingTemplate(
            id: "tpl_pure_count",
            name: "通用纯计数",
            mode: "COUNT",
            defaultPeople: 2,
            itemsJson: CountingSession.encodePresets([
                CountingPreset(id: "pr_cnt_a", name: "项目A", unitPriceCents: 0, colorHex: "#6D9C3B", category: "默认"),
                CountingPreset(id: "pr_cnt_b", name: "项目B", unitPriceCents: 0, colorHex: "#5A8BE8", category: "默认"),
                CountingPreset(id: "pr_cnt_c", name: "项目C", unitPriceCents: 0, colorHex: "#D49046", category: "默认"),
                CountingPreset(id: "pr_cnt_d", name: "项目D", unitPriceCents: 0, colorHex: "#DC6E94", category: "默认")
            ]),
            sortOrder: 8
        )
    ]

    static func merged(storedAll: [CountingTemplate]) -> [CountingTemplate] {
        let byId = Dictionary(uniqueKeysWithValues: storedAll.map { ($0.id, $0) })
        var out: [CountingTemplate] = []
        for def in builtInDefaults {
            if let override = byId[def.id] {
                if override.deletedAt == nil { out.append(override) }
            } else {
                out.append(def)
            }
        }
        let customs = storedAll
            .filter { !builtInIds.contains($0.id) && $0.deletedAt == nil }
            .sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
        out.append(contentsOf: customs)
        return out
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case name, mode
        case defaultPeople = "default_people"
        case costPerPersonCents = "cost_per_person_cents"
        case itemsJson = "items_json"
        case sortOrder = "sort_order"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String = "",
        userId: String = "",
        name: String,
        mode: String = "SCORE",
        defaultPeople: Int = 3,
        costPerPersonCents: Int64 = 0,
        itemsJson: String = "[]",
        sortOrder: Int = 0,
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.userId = userId
        self.name = name
        self.mode = mode
        self.defaultPeople = max(1, min(20, defaultPeople))
        self.costPerPersonCents = max(0, costPerPersonCents)
        self.itemsJson = itemsJson
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.userId = (try? c.decode(String.self, forKey: .userId)) ?? ""
        self.name = (try? c.decode(String.self, forKey: .name)) ?? "自定义模板"
        self.mode = (try? c.decode(String.self, forKey: .mode)) ?? "SCORE"
        self.defaultPeople = max(1, min(20, (try? c.decode(Int.self, forKey: .defaultPeople)) ?? 3))
        self.costPerPersonCents = max(0, (try? c.decode(Int64.self, forKey: .costPerPersonCents)) ?? 0)
        self.itemsJson = (try? c.decode(String.self, forKey: .itemsJson)) ?? "[]"
        self.sortOrder = (try? c.decode(Int.self, forKey: .sortOrder)) ?? 0
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

struct CountingSession: Codable, Equatable, Identifiable {
    var id: String
    var userId: String
    var title: String
    var sessionDate: String
    var mode: String // "CURRENCY" | "SCORE" | "COUNT"
    var costPerPersonCents: Int64
    var status: String // "ACTIVE" or "FINISHED"
    var participantsJson: String
    var presetsJson: String
    var note: String
    var createdAt: Int64
    var updatedAt: Int64
    var deletedAt: Int64?

    var modeEnum: CountingMode { CountingMode.from(mode) }
    var isFinished: Bool { status == "FINISHED" }
    var hasCostTarget: Bool { modeEnum == .currency && costPerPersonCents > 0 }
    var totalCostCents: Int64 { costPerPersonCents * Int64(totalPeople) }
    var isSharedWithFriends: Bool {
        let linked = Set(participants.compactMap { ($0.userId ?? "").isEmpty ? nil : $0.userId })
        return linked.count >= 2
    }

    func orderedParticipants(currentUserId: String?) -> [CountingParticipant] {
        let list = participants
        guard let uid = currentUserId, !uid.isEmpty else { return list }
        guard let myIdx = list.firstIndex(where: { $0.userId == uid }), myIdx > 0 else { return list }
        var reordered = list
        let me = reordered.remove(at: myIdx)
        reordered.insert(me, at: 0)
        return reordered
    }

    var participants: [CountingParticipant] {
        guard let data = participantsJson.data(using: .utf8),
              let list = try? JSONDecoder().decode([CountingParticipant].self, from: data) else {
            return []
        }
        return list
    }

    var presets: [CountingPreset] {
        guard let data = presetsJson.data(using: .utf8),
              let list = try? JSONDecoder().decode([CountingPreset].self, from: data) else {
            return []
        }
        return list
    }

    var totalPeople: Int { participants.count }
    var totalQuantity: Int { participants.reduce(0) { $0 + $1.totalQuantity } }
    var totalCents: Int64 { participants.reduce(Int64(0)) { $0 + $1.totalCents } }

    var averagePerPersonCents: Int64 {
        let count = participants.count
        guard count > 0 else { return 0 }
        return Int64((Double(totalCents) / Double(count)).rounded())
    }

    /// All unique (name, unitPriceCents) items already added by anyone in this session for 1-tap reuse
    var tableDishCatalog: [(name: String, unitPriceCents: Int64)] {
        var seen = Set<String>()
        var out: [(name: String, unitPriceCents: Int64)] = []
        for person in participants {
            for item in person.items {
                let key = "\(item.name)|\(item.unitPriceCents)"
                if seen.insert(key).inserted {
                    out.append((item.name, item.unitPriceCents))
                }
            }
        }
        return out
    }

    static func encodeParticipants(_ list: [CountingParticipant]) -> String {
        guard let data = try? JSONEncoder().encode(list),
              let str = String(data: data, encoding: .utf8) else { return "[]" }
        return str
    }

    static func encodePresets(_ list: [CountingPreset]) -> String {
        guard let data = try? JSONEncoder().encode(list),
              let str = String(data: data, encoding: .utf8) else { return "[]" }
        return str
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case title
        case sessionDate = "session_date"
        case mode
        case costPerPersonCents = "cost_per_person_cents"
        case status
        case participantsJson = "participants_json"
        case presetsJson = "presets_json"
        case note
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(
        id: String = "",
        userId: String = "",
        title: String,
        sessionDate: String = LuminaFormat.todayYmd(),
        mode: String = "CURRENCY",
        costPerPersonCents: Int64 = 0,
        status: String = "ACTIVE",
        participantsJson: String = "[]",
        presetsJson: String = "[]",
        note: String = "",
        createdAt: Int64 = Date.nowMs,
        updatedAt: Int64 = Date.nowMs,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.userId = userId
        self.title = title
        self.sessionDate = sessionDate
        self.mode = mode
        self.costPerPersonCents = max(0, costPerPersonCents)
        self.status = status
        self.participantsJson = participantsJson
        self.presetsJson = presetsJson
        self.note = note
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.userId = (try? c.decode(String.self, forKey: .userId)) ?? ""
        self.title = (try? c.decode(String.self, forKey: .title)) ?? "轻松计数"
        self.sessionDate = (try? c.decode(String.self, forKey: .sessionDate)) ?? LuminaFormat.todayYmd()
        self.mode = (try? c.decode(String.self, forKey: .mode)) ?? "CURRENCY"
        self.costPerPersonCents = max(0, (try? c.decode(Int64.self, forKey: .costPerPersonCents)) ?? 0)
        self.status = (try? c.decode(String.self, forKey: .status)) ?? "ACTIVE"
        self.participantsJson = (try? c.decode(String.self, forKey: .participantsJson)) ?? "[]"
        self.presetsJson = (try? c.decode(String.self, forKey: .presetsJson)) ?? "[]"
        self.note = (try? c.decode(String.self, forKey: .note)) ?? ""
        self.createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? Date.nowMs
        self.updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? Date.nowMs
        self.deletedAt = try? c.decodeIfPresent(Int64.self, forKey: .deletedAt)
    }
}

// MARK: - Sync & Snapshot Containers

private struct LossyDecodableList<Element: Decodable>: Decodable {
    var elements: [Element]

    private struct Dummy: Decodable {}

    init(from decoder: Decoder) throws {
        var list: [Element] = []
        var container = try decoder.unkeyedContainer()
        while !container.isAtEnd {
            if let item = try? container.decode(Element.self) {
                list.append(item)
            } else {
                _ = try? container.decode(Dummy.self)
            }
        }
        self.elements = list
    }
}

struct SyncPayload: Codable {
    var accounts: [Account] = []
    var categories: [Category] = []
    var transactions: [LedgerTransaction] = []
    var budgets: [Budget] = []
    var recurringBills: [RecurringBill] = []
    var ownedAssets: [OwnedAsset] = []
    var anniversaries: [AnniversaryItem] = []
    var memos: [MemoItem] = []
    var savingsPlans: [SavingsPlan] = []
    var savingsRecords: [SavingsRecord] = []
    var expiryItems: [ExpiryItem] = []
    var timelineEvents: [TimelineEvent] = []
    var todoTasks: [TodoTask] = []
    var goodItems: [GoodItem] = []
    var countingSessions: [CountingSession] = []
    var countingTemplates: [CountingTemplate] = []
    var appHubConfig: CloudAppHubConfig? = nil

    init(
        accounts: [Account] = [],
        categories: [Category] = [],
        transactions: [LedgerTransaction] = [],
        budgets: [Budget] = [],
        recurringBills: [RecurringBill] = [],
        ownedAssets: [OwnedAsset] = [],
        anniversaries: [AnniversaryItem] = [],
        memos: [MemoItem] = [],
        savingsPlans: [SavingsPlan] = [],
        savingsRecords: [SavingsRecord] = [],
        expiryItems: [ExpiryItem] = [],
        timelineEvents: [TimelineEvent] = [],
        todoTasks: [TodoTask] = [],
        goodItems: [GoodItem] = [],
        countingSessions: [CountingSession] = [],
        countingTemplates: [CountingTemplate] = [],
        appHubConfig: CloudAppHubConfig? = nil
    ) {
        self.accounts = accounts
        self.categories = categories
        self.transactions = transactions
        self.budgets = budgets
        self.recurringBills = recurringBills
        self.ownedAssets = ownedAssets
        self.anniversaries = anniversaries
        self.memos = memos
        self.savingsPlans = savingsPlans
        self.savingsRecords = savingsRecords
        self.expiryItems = expiryItems
        self.timelineEvents = timelineEvents
        self.todoTasks = todoTasks
        self.goodItems = goodItems
        self.countingSessions = countingSessions
        self.countingTemplates = countingTemplates
        self.appHubConfig = appHubConfig
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        accounts = (try? c.decode(LossyDecodableList<Account>.self, forKey: .accounts))?.elements ?? []
        categories = (try? c.decode(LossyDecodableList<Category>.self, forKey: .categories))?.elements ?? []
        transactions = (try? c.decode(LossyDecodableList<LedgerTransaction>.self, forKey: .transactions))?.elements ?? []
        budgets = (try? c.decode(LossyDecodableList<Budget>.self, forKey: .budgets))?.elements ?? []
        recurringBills = (try? c.decode(LossyDecodableList<RecurringBill>.self, forKey: .recurringBills))?.elements ?? []
        ownedAssets = (try? c.decode(LossyDecodableList<OwnedAsset>.self, forKey: .ownedAssets))?.elements ?? []
        anniversaries = (try? c.decode(LossyDecodableList<AnniversaryItem>.self, forKey: .anniversaries))?.elements ?? []
        memos = (try? c.decode(LossyDecodableList<MemoItem>.self, forKey: .memos))?.elements ?? []
        savingsPlans = (try? c.decode(LossyDecodableList<SavingsPlan>.self, forKey: .savingsPlans))?.elements ?? []
        savingsRecords = (try? c.decode(LossyDecodableList<SavingsRecord>.self, forKey: .savingsRecords))?.elements ?? []
        expiryItems = (try? c.decode(LossyDecodableList<ExpiryItem>.self, forKey: .expiryItems))?.elements ?? []
        timelineEvents = (try? c.decode(LossyDecodableList<TimelineEvent>.self, forKey: .timelineEvents))?.elements ?? []
        todoTasks = (try? c.decode(LossyDecodableList<TodoTask>.self, forKey: .todoTasks))?.elements ?? []
        goodItems = (try? c.decode(LossyDecodableList<GoodItem>.self, forKey: .goodItems))?.elements ?? []
        countingSessions = (try? c.decode(LossyDecodableList<CountingSession>.self, forKey: .countingSessions))?.elements ?? []
        countingTemplates = (try? c.decode(LossyDecodableList<CountingTemplate>.self, forKey: .countingTemplates))?.elements ?? []
        appHubConfig = try? c.decodeIfPresent(CloudAppHubConfig.self, forKey: .appHubConfig)
    }
}

struct LedgerSnapshot: Equatable {
    var accounts: [Account] = []
    var categories: [Category] = []
    var transactions: [LedgerTransaction] = []
    var budgets: [Budget] = []
    var recurringBills: [RecurringBill] = []
    var ownedAssets: [OwnedAsset] = []
    var anniversaries: [AnniversaryItem] = []
    var memos: [MemoItem] = []
    var savingsPlans: [SavingsPlan] = []
    var savingsRecords: [SavingsRecord] = []
    var expiryItems: [ExpiryItem] = []
    var timelineEvents: [TimelineEvent] = []
    var todoTasks: [TodoTask] = []
    var goodItems: [GoodItem] = []
    var countingSessions: [CountingSession] = []
    var countingTemplates: [CountingTemplate] = CountingTemplate.builtInDefaults
}

struct DailyReminderConfig: Codable, Equatable {
    var enabled: Bool = false
    var hour: Int = 21
    var minute: Int = 0
    var message: String = "随手一记，记录今天的每一笔收支吧"

    var formattedTime: String {
        String(format: "%02d:%02d", hour, minute)
    }
}

// MARK: - Formatters & Utilities

extension Date {
    static var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000.0) }
    var ms: Int64 { Int64(self.timeIntervalSince1970 * 1000.0) }
    init(ms: Int64) { self.init(timeIntervalSince1970: Double(ms) / 1000.0) }
}

extension Array where Element == Category {
    func sortedWithOtherLast() -> [Category] {
        self.sorted { a, b in
            if a.isOtherCategory != b.isOtherCategory { return !a.isOtherCategory }
            if a.sortOrder != b.sortOrder { return a.sortOrder < b.sortOrder }
            return a.createdAt < b.createdAt
        }
    }
}

enum LuminaFormat {
    private static let ymdFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let ymFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM"
        return f
    }()

    private static let dotDateHourFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy.MM.dd.HH"
        return f
    }()

    private static let reminderFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy.MM.dd HH:mm"
        return f
    }()

    private static let hmFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    static func genId(_ prefix: String) -> String {
        "\(prefix)_\(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12).lowercased())"
    }

    static func todayYmd() -> String { ymdFormatter.string(from: Date()) }
    static func currentYm() -> String { ymFormatter.string(from: Date()) }
    static func currentHm() -> String { hmFormatter.string(from: Date()) }
    static func ymd(from date: Date) -> String { ymdFormatter.string(from: date) }
    static func ymd(fromMs ms: Int64) -> String { ymdFormatter.string(from: Date(ms: ms)) }
    static func ym(fromMs ms: Int64) -> String { ymFormatter.string(from: Date(ms: ms)) }
    static func dotDateHour(fromMs ms: Int64) -> String { dotDateHourFormatter.string(from: Date(ms: ms)) }
    static func reminderDateTime(fromMs ms: Int64) -> String { reminderFormatter.string(from: Date(ms: ms)) }

    static func date(fromYmd ymd: String) -> Date {
        ymdFormatter.date(from: ymd) ?? Date()
    }

    static func occurredAtMs(forDate date: Date) -> Int64 {
        let cal = Calendar.current
        let nowComp = cal.dateComponents([.hour, .minute, .second], from: Date())
        var comp = cal.dateComponents([.year, .month, .day], from: date)
        comp.hour = nowComp.hour
        comp.minute = nowComp.minute
        comp.second = nowComp.second
        return (cal.date(from: comp) ?? date).ms
    }

    static func shiftYm(_ ym: String, byMonths delta: Int) -> String {
        guard let d = ymFormatter.date(from: ym),
              let shifted = Calendar.current.date(byAdding: .month, value: delta, to: d) else {
            return ym
        }
        return ymFormatter.string(from: shifted)
    }

    static func ymDisplay(_ ym: String) -> String {
        let parts = ym.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]) else { return ym }
        return "\(y)年\(m)月"
    }

    static func monthBadge(_ ym: String) -> String {
        let cur = currentYm()
        if ym == cur { return "本月" }
        if ym == shiftYm(cur, byMonths: -1) { return "上月" }
        let parts = ym.split(separator: "-")
        if parts.count == 2, let m = Int(parts[1]) { return "\(m)月" }
        return ym
    }

    static func daysInMonth(_ ym: String) -> Int {
        guard let d = ymFormatter.date(from: ym),
              let range = Calendar.current.range(of: .day, in: .month, for: d) else { return 30 }
        return range.count
    }

    static func daysBetween(startYmd: String, endYmd: String) -> Int {
        let cal = Calendar.current
        let d1 = cal.startOfDay(for: date(fromYmd: startYmd))
        let d2 = cal.startOfDay(for: date(fromYmd: endYmd))
        return cal.dateComponents([.day], from: d1, to: d2).day ?? 0
    }

    static func dayGroupLabel(_ dateKey: String) -> String {
        let cal = Calendar.current
        let today = ymd(from: Date())
        let yest = ymd(from: cal.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        let beforeYest = ymd(from: cal.date(byAdding: .day, value: -2, to: Date()) ?? Date())
        if dateKey == today { return "今天" }
        if dateKey == yest { return "昨天" }
        if dateKey == beforeYest { return "前天" }
        let parts = dateKey.split(separator: "-")
        if parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) {
            let curYear = cal.component(.year, from: Date())
            return y == curYear ? "\(m)月\(d)日" : String(format: "%d.%02d.%02d", y, m, d)
        }
        return dateKey
    }

    static func computeExpireDate(startYmd: String, value: Int, unit: String) -> String {
        let base = date(fromYmd: startYmd)
        let v = max(1, value)
        let cal = Calendar.current
        let out: Date
        switch unit {
        case "DAYS": out = cal.date(byAdding: .day, value: v, to: base) ?? base
        case "MONTHS": out = cal.date(byAdding: .month, value: v, to: base) ?? base
        case "YEARS": out = cal.date(byAdding: .year, value: v, to: base) ?? base
        default: out = base
        }
        return ymd(from: out)
    }

    static func yuan(_ cents: Int64, hidden: Bool = false) -> String {
        if hidden { return "¥ ****" }
        let sign = cents < 0 ? "-" : ""
        let val = Double(abs(cents)) / 100.0
        return String(format: "%@¥%.2f", sign, val)
    }

    static func yuanSpaced(_ cents: Int64, hidden: Bool = false) -> String {
        if hidden { return "¥ ****" }
        let sign = cents < 0 ? "-" : ""
        let val = Double(abs(cents)) / 100.0
        return String(format: "%@¥ %.2f", sign, val)
    }

    static func yuanCompact(_ cents: Int64, hidden: Bool = false) -> String {
        if hidden { return "****" }
        let sign = cents < 0 ? "-" : ""
        let val = Double(abs(cents)) / 100.0
        if val >= 10000.0 { return String(format: "%@¥%.2f万", sign, val / 10000.0) }
        if val.truncatingRemainder(dividingBy: 1.0) == 0 { return String(format: "%@¥%.0f", sign, val) }
        return String(format: "%@¥%.2f", sign, val)
    }

    static func centsToInput(_ cents: Int64) -> String {
        if cents <= 0 { return "" }
        let val = Double(cents) / 100.0
        if val.truncatingRemainder(dividingBy: 1.0) == 0 { return String(format: "%.0f", val) }
        let s = String(format: "%.2f", val)
        return s.hasSuffix("0") ? String(s.dropLast()) : s
    }

    static func parseExpressionToCents(_ expr: String) -> Int64 {
        let clean = expr.replacingOccurrences(of: " ", with: "")
        guard !clean.isEmpty else { return 0 }
        let pattern = "[+-]?[0-9]*\\.?[0-9]+"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        let ns = clean as NSString
        let matches = regex.matches(in: clean, range: NSRange(location: 0, length: ns.length))
        var total = 0.0
        for m in matches {
            if let v = Double(ns.substring(with: m.range)) {
                total += v
            }
        }
        return max(0, Int64((total * 100.0).rounded()))
    }

    static func momDelta(current: Int64, previous: Int64) -> (text: String, diff: Int64) {
        let diff = current - previous
        if previous == 0 && current == 0 { return ("持平", 0) }
        if previous == 0 { return ("较上月新增", diff) }
        let pct = (Double(diff) / Double(abs(previous))) * 100.0
        let sign = pct >= 0 ? "+" : ""
        return (String(format: "较上月 %@%.0f%%", sign, pct), diff)
    }

    // MARK: Milk Tea Detection (1:1 Android BillCalendarDialog)

    static let milkTeaKeywords: [String] = [
        "奶茶", "茶饮", "饮品", "果茶", "柠檬茶", "轻乳茶", "牛乳", "鲜奶", "芝士", "芋泥", "波波",
        "杨枝甘露", "烧仙草", "抹茶", "乌龙", "拿铁", "美式", "咖啡", "生椰", "伯牙", "桂馥", "多肉",
        "霸王茶姬", "喜茶", "奈雪", "茶百道", "古茗", "蜜雪", "冰城", "一点点", "沪上阿姨", "茶颜",
        "书亦", "coco", "库迪", "瑞幸", "星巴克", "益禾堂", "甜啦啦", "茉莉奶白", "爷爷不泡茶", "柠季",
        "乐乐茶", "七分甜", "阿嬷手作", "茶话弄", "百分茶", "茶救星球", "眷茶", "悸动"
    ]

    static func isMilkTeaTransaction(_ tx: LedgerTransaction, category: Category?) -> Bool {
        guard tx.txType == .expense else { return false }
        let catName = (category?.name ?? "").lowercased()
        let noteLower = tx.note.lowercased()
        if catName.contains("奶茶") || catName.contains("茶饮") || catName.contains("饮品")
            || catName.contains("咖啡") || catName.contains("饮料") || category?.iconKey == "local_cafe" {
            return true
        }
        return milkTeaKeywords.contains { noteLower.contains($0) }
    }

    // MARK: Recurring Schedule Helpers (1:1 Android)

    static func parseIntCsv(_ csv: String, min minVal: Int, max maxVal: Int) -> [Int] {
        let nums = csv
            .split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            .filter { $0 >= minVal && $0 <= maxVal }
        return Array(Set(nums)).sorted()
    }

    static func weekdayShort(_ isoDay: Int) -> String {
        switch isoDay {
        case 1: return "周一"
        case 2: return "周二"
        case 3: return "周三"
        case 4: return "周四"
        case 5: return "周五"
        case 6: return "周六"
        case 7: return "周日"
        default: return "周\(isoDay)"
        }
    }

    static func daysInMonth(year: Int, month: Int) -> Int {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        let cal = Calendar.current
        guard let d = cal.date(from: comps), let range = cal.range(of: .day, in: .month, for: d) else { return 30 }
        return range.count
    }

    /// Resolves day 1..31 inside a target (year, month). If the month has fewer days (28/29/30),
    /// applies shortMonthAdvanceDays (0 = last day of month, X = X days earlier than month end).
    static func resolveRecurringDayInMonth(year: Int, month: Int, desiredDay: Int, shortMonthAdvanceDays: Int) -> Int {
        let maxDay = daysInMonth(year: year, month: month)
        let clampedDesired = max(1, min(31, desiredDay))
        if clampedDesired <= maxDay {
            return clampedDesired
        }
        return max(1, maxDay - max(0, shortMonthAdvanceDays))
    }

    static func dateForYmd(year: Int, month: Int, day: Int, hour: Int = 9, minute: Int = 0) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return Calendar.current.date(from: comps) ?? Date()
    }

    static func computeNextRecurringRunAt(
        frequency: String,
        dayOfPeriod: Int,
        shortMonthAdvanceDays: Int = 0,
        customMonthsCsv: String = "",
        customWeekdaysCsv: String = "",
        endDate: String? = nil,
        afterMs: Int64 = Date.nowMs,
        includeStartDay: Bool = false
    ) -> Int64 {
        let cal = Calendar.current
        let baseDate = Date(ms: afterMs)
        let baseStart = cal.startOfDay(for: baseDate)
        let startDayOffset = includeStartDay ? 0 : 1

        if frequency == "WEEKLY" {
            let allowedList = parseIntCsv(customWeekdaysCsv, min: 1, max: 7)
            let allowedSet = allowedList.isEmpty ? Set(1...7) : Set(allowedList)
            for offset in startDayOffset...370 {
                if let cand = cal.date(byAdding: .day, value: offset, to: baseStart) {
                    let wd = cal.component(.weekday, from: cand) // 1=Sun, 2=Mon..7=Sat
                    let iso = wd == 1 ? 7 : wd - 1
                    if allowedSet.contains(iso) {
                        var comps = cal.dateComponents([.year, .month, .day], from: cand)
                        comps.hour = 9
                        comps.minute = 0
                        return (cal.date(from: comps) ?? cand).ms
                    }
                }
            }
            return (cal.date(byAdding: .day, value: 7, to: baseStart) ?? baseDate).ms
        }

        let baseComps = cal.dateComponents([.year, .month, .day], from: baseStart)
        let baseYear = baseComps.year ?? 2026
        let baseMonth = baseComps.month ?? 1
        let parsedMonths = parseIntCsv(customMonthsCsv, min: 1, max: 12)
        let targetMonths: Set<Int>
        if !parsedMonths.isEmpty {
            targetMonths = Set(parsedMonths)
        } else if frequency == "YEARLY" {
            targetMonths = [baseMonth]
        } else {
            targetMonths = Set(1...12)
        }

        let thresholdDate = cal.date(byAdding: .day, value: startDayOffset, to: baseStart) ?? baseStart
        for monthOffset in 0...48 {
            let totalM = (baseYear * 12 + (baseMonth - 1)) + monthOffset
            let y = totalM / 12
            let m = (totalM % 12) + 1
            guard targetMonths.contains(m) else { continue }
            let d = resolveRecurringDayInMonth(
                year: y,
                month: m,
                desiredDay: dayOfPeriod,
                shortMonthAdvanceDays: shortMonthAdvanceDays
            )
            let candDayStart = dateForYmd(year: y, month: m, day: d, hour: 0, minute: 0)
            if candDayStart >= thresholdDate {
                return dateForYmd(year: y, month: m, day: d, hour: 9, minute: 0).ms
            }
        }
        return (cal.date(byAdding: .month, value: 1, to: baseDate) ?? baseDate).ms
    }
}
