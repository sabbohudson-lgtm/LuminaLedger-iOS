import SwiftUI

private struct ExpiryFilterTab: Identifiable {
    let id: String
    let label: String
}

private let expiryFilterTabs: [ExpiryFilterTab] = [
    ExpiryFilterTab(id: "ALL", label: "全部"),
    ExpiryFilterTab(id: "MEMBERSHIP", label: "会员订阅"),
    ExpiryFilterTab(id: "PRODUCT", label: "商品保质期"),
    ExpiryFilterTab(id: "SOON", label: "30天内到期")
]

struct ExpiryTrackerView: View {
    @EnvironmentObject var store: AppStore
    @State private var filter = "ALL" // ALL | MEMBERSHIP | PRODUCT | SOON
    @State private var editing: ExpiryItem? = nil
    @State private var showEditor = false

    private var filtered: [ExpiryItem] {
        store.snapshot.expiryItems.filter { item in
            switch filter {
            case "MEMBERSHIP": return item.itemType == "MEMBERSHIP"
            case "PRODUCT": return item.itemType == "PRODUCT"
            case "SOON": return item.daysRemaining <= 30
            default: return true
            }
        }
    }

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(expiryFilterTabs) { tab in
                                let active = filter == tab.id
                                Button { filter = tab.id } label: {
                                    Text(tab.label)
                                        .font(.system(size: 12.5, weight: active ? .bold : .medium))
                                        .foregroundColor(active ? .white : p.textSecondary)
                                        .padding(.horizontal, 13).padding(.vertical, 6)
                                        .background(active ? p.primary : p.surface)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    if filtered.isEmpty {
                        LuminaCard(cornerRadius: 20, padding: 28) {
                            Text("暂无会员或商品记录，点右上角「+」管理订阅与保质期")
                                .font(.system(size: 13)).foregroundColor(p.textMuted).frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(filtered) { item in
                            let days = item.daysRemaining
                            let urgent = days <= 7
                            let accent = urgent ? p.expense : Color(hex: item.colorHex)
                            let pillText = days < 0 ? "已过期 \(-days) 天" : (days == 0 ? "今天到期" : "剩余 \(days) 天")

                            LuminaCard(cornerRadius: 20, padding: 15) {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        CategoryIconBadge(iconKey: item.itemType == "PRODUCT" ? "shopping_bag" : "card_membership", color: accent, size: 40)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.name).font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary)
                                            Text("\(item.itemType == "PRODUCT" ? "商品" : "会员") · \(item.category) · 到期 \(item.expireDate)")
                                                .font(.system(size: 11.5).monospacedDigit()).foregroundColor(p.textMuted)
                                        }
                                        Spacer()
                                        Text(pillText)
                                            .font(.system(size: 12, weight: .bold).monospacedDigit())
                                            .foregroundColor(accent)
                                            .padding(.horizontal, 10).padding(.vertical, 4)
                                            .background(accent.opacity(0.14))
                                            .clipShape(Capsule())
                                    }

                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(p.surfaceElevated)
                                            Capsule().fill(accent).frame(width: geo.size.width * CGFloat(item.remainingProgress))
                                        }
                                    }.frame(height: 5)

                                    if item.priceCents > 0 || !item.note.isEmpty {
                                        HStack {
                                            if item.priceCents > 0 {
                                                Text("费用 \(LuminaFormat.yuan(item.priceCents, hidden: store.hideAmounts))")
                                                    .font(.system(size: 12).monospacedDigit()).foregroundColor(p.textSecondary)
                                            }
                                            Spacer()
                                            if !item.note.isEmpty {
                                                Text(item.note).font(.system(size: 12)).foregroundColor(p.textMuted).lineLimit(1)
                                            }
                                        }
                                    }
                                }
                            }
                            .onTapGesture { editing = item; showEditor = true }
                            .contextMenu {
                                Button { editing = item; showEditor = true } label: { Label("编辑", systemImage: "pencil") }
                                Button(role: .destructive) { store.deleteExpiryItem(item.id) } label: { Label("删除", systemImage: "trash") }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("会员与保质期")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = nil; showEditor = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showEditor) { ExpiryEditorSheet(editing: editing) }
    }
}

private struct ExpiryEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: ExpiryItem?

    @State private var name = ""
    @State private var itemType = "MEMBERSHIP"
    @State private var category = "视频音乐"
    @State private var startDate = Date()
    @State private var durationValue = 30
    @State private var durationUnit = "DAYS"
    @State private var customExpireDate = Date().addingTimeInterval(86400 * 30)
    @State private var priceText = ""
    @State private var note = ""

    private let memCats = ["视频音乐", "云服务", "购物会员", "工具软件", "游戏权益", "健身出行", "其他"]
    private let prodCats = ["护肤美妆", "食品饮品", "药品保健", "日用消耗", "宠物用品", "其他"]

    private var computedExpireYmd: String {
        if durationUnit == "CUSTOM" { return LuminaFormat.ymd(from: customExpireDate) }
        return LuminaFormat.computeExpireDate(startYmd: LuminaFormat.ymd(from: startDate), value: durationValue, unit: durationUnit)
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("类型", selection: $itemType) {
                    Text("会员订阅").tag("MEMBERSHIP")
                    Text("商品保质期").tag("PRODUCT")
                }.pickerStyle(.segmented)
                .onChange(of: itemType) { t in
                    category = (t == "PRODUCT" ? prodCats : memCats).first ?? "其他"
                }

                TextField(itemType == "PRODUCT" ? "商品名称（如 牛奶、防晒霜）" : "会员名称（如 iCloud+、网易云黑胶）", text: $name)
                Picker("分类", selection: $category) {
                    ForEach(itemType == "PRODUCT" ? prodCats : memCats, id: \.self) { Text($0).tag($0) }
                }
                DatePicker(itemType == "PRODUCT" ? "生产 / 开封日期" : "订阅日期", selection: $startDate, displayedComponents: .date)
                Picker("到期方式", selection: $durationUnit) {
                    Text("按天数").tag("DAYS")
                    Text("按月数").tag("MONTHS")
                    Text("按年数").tag("YEARS")
                    Text("自定义到期日").tag("CUSTOM")
                }
                if durationUnit == "CUSTOM" {
                    DatePicker("到期日期", selection: $customExpireDate, displayedComponents: .date)
                } else {
                    Stepper("时长：\(durationValue) \(durationUnit == "DAYS" ? "天" : (durationUnit == "MONTHS" ? "个月" : "年"))", value: $durationValue, in: 1...3650)
                    HStack { Text("推算到期日"); Spacer(); Text(computedExpireYmd).fontWeight(.bold).monospacedDigit() }
                }
                TextField("订阅费 / 价格（选填，元）", text: $priceText).keyboardType(.decimalPad)
                TextField("备注（选填）", text: $note)
            }
            .navigationTitle(editing != nil ? "编辑到期记录" : "新增会员 / 商品")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        let row = ExpiryItem(
                            id: editing?.id ?? "",
                            userId: store.currentUser?.id ?? "",
                            name: name,
                            itemType: itemType,
                            category: category,
                            startDate: LuminaFormat.ymd(from: startDate),
                            durationValue: durationValue,
                            durationUnit: durationUnit,
                            expireDate: computedExpireYmd,
                            priceCents: Int64(((Double(priceText) ?? 0) * 100).rounded()),
                            colorHex: editing?.colorHex ?? "#7D6EE7",
                            note: note,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveExpiryItem(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                if let e = editing {
                    name = e.name; itemType = e.itemType; category = e.category
                    startDate = LuminaFormat.date(fromYmd: e.startDate)
                    durationValue = e.durationValue; durationUnit = e.durationUnit
                    customExpireDate = LuminaFormat.date(fromYmd: e.expireDate)
                    priceText = e.priceCents > 0 ? LuminaFormat.centsToInput(e.priceCents) : ""
                    note = e.note
                }
            }
        }
    }
}
