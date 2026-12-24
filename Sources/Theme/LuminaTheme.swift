import SwiftUI
import UIKit

enum AppThemeStyle: String, CaseIterable, Identifiable {
    case lavenderWhite = "LAVENDER_WHITE"
    case pinkWhite = "PINK_WHITE"
    case skyBlueWhite = "SKY_BLUE_WHITE"
    case mintWhite = "MINT_WHITE"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .lavenderWhite: return "淡紫白"
        case .pinkWhite: return "浅粉白"
        case .skyBlueWhite: return "晴空蓝白"
        case .mintWhite: return "薄荷绿白"
        }
    }

    var subtitle: String {
        switch self {
        case .lavenderWhite: return "柔和淡紫 · 极简通透"
        case .pinkWhite: return "樱花粉白 · 温柔治愈"
        case .skyBlueWhite: return "澄澈晴蓝 · 清爽轻盈"
        case .mintWhite: return "清新薄荷 · 舒适护眼"
        }
    }

    static func from(_ raw: String) -> AppThemeStyle {
        AppThemeStyle(rawValue: raw) ?? .lavenderWhite
    }

    var palette: LuminaPalette {
        switch self {
        case .lavenderWhite:
            return LuminaPalette(
                background: Color(hex: "#F6F7FC"),
                topGlow: Color(hex: "#DFE5FF"),
                midGlow: Color(hex: "#ECE8FF"),
                surface: .white,
                surfaceElevated: Color(hex: "#F4F5FB"),
                cardBorder: Color(hex: "#ECEEF8"),
                cardShadow: Color(hex: "#7A7CF6"),
                textPrimary: Color(hex: "#1F2237"),
                textSecondary: Color(hex: "#5A6078"),
                textMuted: Color(hex: "#9196AA"),
                primary: Color(hex: "#7B7AF7"),
                primaryLight: Color(hex: "#9390FC"),
                primarySoft: Color(hex: "#EEEEFE"),
                wavePrimary: Color(hex: "#AABAFD"),
                waveSecondary: Color(hex: "#B5C0FF"),
                income: Color(hex: "#289D77"),
                incomeSoft: Color(hex: "#EAF7F1"),
                expense: Color(hex: "#DC6E79"),
                expenseSoft: Color(hex: "#FDF0F2"),
                transfer: Color(hex: "#EB9B54"),
                transferSoft: Color(hex: "#FFF4E8"),
                donutColors: [Color(hex: "#8B8AF8"), Color(hex: "#78A5FA"), Color(hex: "#FBC490"), Color(hex: "#DADDE8"), Color(hex: "#A78BFA"), Color(hex: "#93C5FD")]
            )
        case .pinkWhite:
            return LuminaPalette(
                background: Color(hex: "#FDF6F8"),
                topGlow: Color(hex: "#FFDFE9"),
                midGlow: Color(hex: "#FFEBF1"),
                surface: .white,
                surfaceElevated: Color(hex: "#FDF0F4"),
                cardBorder: Color(hex: "#F8E3EA"),
                cardShadow: Color(hex: "#F06D97"),
                textPrimary: Color(hex: "#281D24"),
                textSecondary: Color(hex: "#6B5561"),
                textMuted: Color(hex: "#9E8A95"),
                primary: Color(hex: "#F06D97"),
                primaryLight: Color(hex: "#F78FB1"),
                primarySoft: Color(hex: "#FFEBF1"),
                wavePrimary: Color(hex: "#FFBDD2"),
                waveSecondary: Color(hex: "#FFCFE0"),
                income: Color(hex: "#289D77"),
                incomeSoft: Color(hex: "#EAF7F1"),
                expense: Color(hex: "#DC6788"),
                expenseSoft: Color(hex: "#FEF0F4"),
                transfer: Color(hex: "#EB9B54"),
                transferSoft: Color(hex: "#FFF4E8"),
                donutColors: [Color(hex: "#F482A6"), Color(hex: "#78A5FA"), Color(hex: "#FBC490"), Color(hex: "#E3D8DD"), Color(hex: "#B39DDB"), Color(hex: "#F8BBD0")]
            )
        case .skyBlueWhite:
            return LuminaPalette(
                background: Color(hex: "#F4F8FE"),
                topGlow: Color(hex: "#D8EBFF"),
                midGlow: Color(hex: "#E5F2FF"),
                surface: .white,
                surfaceElevated: Color(hex: "#F0F6FD"),
                cardBorder: Color(hex: "#E3EEF9"),
                cardShadow: Color(hex: "#5A98F8"),
                textPrimary: Color(hex: "#1B2436"),
                textSecondary: Color(hex: "#52627A"),
                textMuted: Color(hex: "#8B99AE"),
                primary: Color(hex: "#5A98F8"),
                primaryLight: Color(hex: "#7CB0FC"),
                primarySoft: Color(hex: "#EAF3FF"),
                wavePrimary: Color(hex: "#ABD0FF"),
                waveSecondary: Color(hex: "#C2DCFF"),
                income: Color(hex: "#289D77"),
                incomeSoft: Color(hex: "#EAF7F1"),
                expense: Color(hex: "#DC6E79"),
                expenseSoft: Color(hex: "#FDF0F2"),
                transfer: Color(hex: "#EB9B54"),
                transferSoft: Color(hex: "#FFF4E8"),
                donutColors: [Color(hex: "#66A1FB"), Color(hex: "#8B8AF8"), Color(hex: "#FBC490"), Color(hex: "#D8E0EB"), Color(hex: "#5EEAD4"), Color(hex: "#93C5FD")]
            )
        case .mintWhite:
            return LuminaPalette(
                background: Color(hex: "#F3FBF8"),
                topGlow: Color(hex: "#D5F5EA"),
                midGlow: Color(hex: "#E3F9F1"),
                surface: .white,
                surfaceElevated: Color(hex: "#EEF8F4"),
                cardBorder: Color(hex: "#DFEFE9"),
                cardShadow: Color(hex: "#2FB895"),
                textPrimary: Color(hex: "#1A2A26"),
                textSecondary: Color(hex: "#4F6962"),
                textMuted: Color(hex: "#869E97"),
                primary: Color(hex: "#2FB895"),
                primaryLight: Color(hex: "#55CCA9"),
                primarySoft: Color(hex: "#E6F8F2"),
                wavePrimary: Color(hex: "#9DE6D2"),
                waveSecondary: Color(hex: "#B7EFE0"),
                income: Color(hex: "#289D77"),
                incomeSoft: Color(hex: "#EAF7F1"),
                expense: Color(hex: "#DC6E79"),
                expenseSoft: Color(hex: "#FDF0F2"),
                transfer: Color(hex: "#EB9B54"),
                transferSoft: Color(hex: "#FFF4E8"),
                donutColors: [Color(hex: "#45C2A1"), Color(hex: "#78A5FA"), Color(hex: "#FBC490"), Color(hex: "#D6E2DE"), Color(hex: "#8B8AF8"), Color(hex: "#80CBC4")]
            )
        }
    }
}

struct LuminaPalette {
    let background: Color
    let topGlow: Color
    let midGlow: Color
    let surface: Color
    let surfaceElevated: Color
    let cardBorder: Color
    let cardShadow: Color
    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color
    let primary: Color
    let primaryLight: Color
    let primarySoft: Color
    let wavePrimary: Color
    let waveSecondary: Color
    let income: Color
    let incomeSoft: Color
    let expense: Color
    let expenseSoft: Color
    let transfer: Color
    let transferSoft: Color
    let donutColors: [Color]
}

extension Color {
    init(hex: String, fallback: Color = Color(red: 0.482, green: 0.478, blue: 0.969)) {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard clean.count == 6, let val = UInt64(clean, radix: 16) else {
            self = fallback
            return
        }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - iOS Taptic Engine Haptics

enum HapticManager {
    static func wheelTick(enabled: Bool) {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func keyTap(enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func confirm(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Category Icon Library (SF Symbols for all 76 Android keys)

struct CategoryIconOption: Identifiable, Hashable {
    let key: String
    let label: String
    let group: String
    let symbol: String
    var id: String { key }
}

enum CategoryIconLibrary {
    static let groups = ["全部", "餐饮美食", "购物日常", "交通出行", "居家数码", "娱乐健康", "金融其他"]

    static let colorHexOptions = [
        "#8B8AF8", "#F4729B", "#78A5FA", "#FBC490", "#A78BFA",
        "#7DD3C8", "#F497A9", "#16A37A", "#EB9B54", "#94A3B8"
    ]

    static let options: [CategoryIconOption] = [
        // 餐饮美食
        CategoryIconOption(key: "restaurant", label: "餐饮", group: "餐饮美食", symbol: "fork.knife"),
        CategoryIconOption(key: "local_cafe", label: "奶茶咖啡", group: "餐饮美食", symbol: "cup.and.saucer"),
        CategoryIconOption(key: "fastfood", label: "快餐", group: "餐饮美食", symbol: "takeoutbag.and.cup.and.straw"),
        CategoryIconOption(key: "icecream", label: "零食甜品", group: "餐饮美食", symbol: "birthday.cake"),
        CategoryIconOption(key: "bakery_dining", label: "烘焙", group: "餐饮美食", symbol: "mug"),
        CategoryIconOption(key: "ramen_dining", label: "面食", group: "餐饮美食", symbol: "flame"),
        CategoryIconOption(key: "local_bar", label: "饮品酒水", group: "餐饮美食", symbol: "wineglass"),
        CategoryIconOption(key: "egg_alt", label: "生鲜食材", group: "餐饮美食", symbol: "carrot"),
        // 购物日常
        CategoryIconOption(key: "shopping_bag", label: "购物", group: "购物日常", symbol: "bag"),
        CategoryIconOption(key: "shopping_cart", label: "超市", group: "购物日常", symbol: "cart"),
        CategoryIconOption(key: "checkroom", label: "服饰", group: "购物日常", symbol: "tshirt"),
        CategoryIconOption(key: "local_shipping", label: "快递", group: "购物日常", symbol: "shippingbox"),
        CategoryIconOption(key: "cleaning_services", label: "日用", group: "购物日常", symbol: "sparkles"),
        CategoryIconOption(key: "face_retouching_natural", label: "美妆", group: "购物日常", symbol: "wand.and.stars"),
        CategoryIconOption(key: "pets", label: "宠物", group: "购物日常", symbol: "pawprint"),
        CategoryIconOption(key: "card_giftcard", label: "礼物", group: "购物日常", symbol: "gift"),
        // 交通出行
        CategoryIconOption(key: "directions_subway", label: "地铁公交", group: "交通出行", symbol: "tram"),
        CategoryIconOption(key: "directions_car", label: "打车开车", group: "交通出行", symbol: "car"),
        CategoryIconOption(key: "local_gas_station", label: "加油充电", group: "交通出行", symbol: "fuelpump"),
        CategoryIconOption(key: "flight", label: "旅行机票", group: "交通出行", symbol: "airplane"),
        CategoryIconOption(key: "hotel", label: "酒店住宿", group: "交通出行", symbol: "bed.double"),
        CategoryIconOption(key: "pedal_bike", label: "骑行", group: "交通出行", symbol: "bicycle"),
        // 居家数码
        CategoryIconOption(key: "home", label: "居家房租", group: "居家数码", symbol: "house"),
        CategoryIconOption(key: "water_drop", label: "水电燃气", group: "居家数码", symbol: "drop"),
        CategoryIconOption(key: "wifi", label: "话费宽带", group: "居家数码", symbol: "wifi"),
        CategoryIconOption(key: "devices", label: "数码电子", group: "居家数码", symbol: "laptopcomputer"),
        CategoryIconOption(key: "smartphone", label: "手机配件", group: "居家数码", symbol: "iphone"),
        CategoryIconOption(key: "headphones", label: "影音外设", group: "居家数码", symbol: "headphones"),
        CategoryIconOption(key: "chair", label: "家具家电", group: "居家数码", symbol: "sofa"),
        CategoryIconOption(key: "build", label: "维修服务", group: "居家数码", symbol: "wrench.and.screwdriver"),
        // 娱乐健康
        CategoryIconOption(key: "sports_esports", label: "游戏娱乐", group: "娱乐健康", symbol: "gamecontroller"),
        CategoryIconOption(key: "movie", label: "电影演出", group: "娱乐健康", symbol: "film"),
        CategoryIconOption(key: "music_note", label: "音乐", group: "娱乐健康", symbol: "music.note"),
        CategoryIconOption(key: "fitness_center", label: "运动健身", group: "娱乐健康", symbol: "figure.run"),
        CategoryIconOption(key: "medical_services", label: "医疗健康", group: "娱乐健康", symbol: "cross.case"),
        CategoryIconOption(key: "medication", label: "药品保健", group: "娱乐健康", symbol: "pills"),
        CategoryIconOption(key: "school", label: "学习培训", group: "娱乐健康", symbol: "graduationcap"),
        CategoryIconOption(key: "menu_book", label: "买书阅读", group: "娱乐健康", symbol: "book"),
        CategoryIconOption(key: "favorite", label: "恋爱约会", group: "娱乐健康", symbol: "heart"),
        CategoryIconOption(key: "redeem", label: "红包人情", group: "娱乐健康", symbol: "envelope.open"),
        // 金融其他
        CategoryIconOption(key: "card_membership", label: "会员订阅", group: "金融其他", symbol: "crown"),
        CategoryIconOption(key: "work", label: "工资薪酬", group: "金融其他", symbol: "briefcase"),
        CategoryIconOption(key: "workspace_premium", label: "奖金提成", group: "金融其他", symbol: "trophy"),
        CategoryIconOption(key: "trending_up", label: "理财收益", group: "金融其他", symbol: "chart.line.uptrend.xyaxis"),
        CategoryIconOption(key: "currency_yen", label: "分红利息", group: "金融其他", symbol: "yensign.circle"),
        CategoryIconOption(key: "bolt", label: "兼职副业", group: "金融其他", symbol: "bolt"),
        CategoryIconOption(key: "receipt_long", label: "报销退款", group: "金融其他", symbol: "doc.text"),
        CategoryIconOption(key: "savings", label: "储蓄存钱", group: "金融其他", symbol: "banknote"),
        CategoryIconOption(key: "credit_card", label: "还款账单", group: "金融其他", symbol: "creditcard"),
        CategoryIconOption(key: "swap_horiz", label: "转账", group: "金融其他", symbol: "arrow.left.arrow.right"),
        CategoryIconOption(key: "settings", label: "其他设置", group: "金融其他", symbol: "hexagon")
    ]

    static func symbol(for key: String) -> String {
        if let found = options.first(where: { $0.key == key }) { return found.symbol }
        switch key {
        case "more_horiz", "category": return "hexagon"
        case "add_circle": return "plus.circle"
        case "payments", "account_balance_wallet", "account_balance", "chat_bubble": return "wallet.pass"
        case "lunch_dining": return "fork.knife"
        case "local_mall": return "bag"
        case "laptop_mac": return "laptopcomputer"
        case "train": return "tram"
        case "local_hospital": return "cross.case"
        default: return "circle.grid.2x2"
        }
    }
}
