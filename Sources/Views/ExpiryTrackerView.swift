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
    @State private var filter = "ALL"
    @State private var viewing: ExpiryItem? = nil
    @State private var renewing: ExpiryItem? = nil
    @State private var editorBox: EditorBox<ExpiryItem>? = nil
    @State private var pendingDeleteId: String? = nil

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
                            expiryRow(item)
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
                Button { editorBox = EditorBox(item: nil) } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $viewing) { item in expiryDetailSheet(item) }
        .sheet(item: $renewing) { item in RenewExpirySheet(item: item) }
        .sheet(item: $editorBox) { box in ExpiryEditorSheet(editing: box.item) }
        .alert("确认删除这条到期记录？", isPresented: Binding(
            get: { pendingDeleteId != nil },
            set: { if !$0 { pendingDeleteId = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteId = nil }
            Button("确认删除", role: .destructive) {
                if let id = pendingDeleteId { store.deleteExpiryItem(id) }
                pendingDeleteId = nil
            }
        } message: {
            Text("删除后无法恢复。")
        }
    }

    private func expiryRow(_ item: ExpiryItem) -> some View {
        let p = store.themeStyle.palette
        let days = item.daysRemaining
        let urgent = days <= 7
        let accent = urgent ? p.expense : Color(hex: item.colorHex)
        let pillText = days < 0 ? "已过期 \(-days) 天" : (days == 0 ? "今天到期" : "剩余 \(days) 天")
        let actions = [
            SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primarySoft, fgColor: p.primary) {
                editorBox = EditorBox(item: item)
            },
            SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expenseSoft, fgColor: p.expense) {
                pendingDeleteId = item.id
            }
        ]
        return SwipeActionCard(actions: actions, onTap: { viewing = item }) {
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
        }
        .contextMenu {
            Button { editorBox = EditorBox(item: item) } label: { Label("编辑", systemImage: "pencil") }
            Button(role: .destructive) { pendingDeleteId = item.id } label: { Label("删除", systemImage: "trash") }
        }
    }

    private func expiryDetailSheet(_ item: ExpiryItem) -> some View {
        let p = store.themeStyle.palette
        let days = item.daysRemaining
        let accent = days <= 7 ? p.expense : Color(hex: item.colorHex)
        let pillText = days < 0 ? "已过期 \(-days) 天" : (days == 0 ? "今天到期" : "剩余 \(days) 天")
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(item.name).font(.system(size: 19, weight: .bold)).foregroundColor(p.textPrimary)
                Spacer()
                Text(pillText).font(.system(size: 12, weight: .bold).monospacedDigit())
                    .foregroundColor(accent).padding(.horizontal, 10).padding(.vertical, 4)
                    .background(accent.opacity(0.14)).clipShape(Capsule())
            }
            Divider()
            detailRow("类型", item.itemType == "PRODUCT" ? "商品保质期" : "会员订阅")
            detailRow("分类", item.category)
            detailRow(item.itemType == "PRODUCT" ? "生产/开封日期" : "订阅日期", item.startDate)
            detailRow("到期日期", item.expireDate)
            if item.priceCents > 0 { detailRow("价格/订阅费", LuminaFormat.yuan(item.priceCents, hidden: store.hideAmounts)) }
            if !item.note.isEmpty { detailRow("备注", item.note) }
            Spacer()
            DetailActionFooter(
                deleteTitle: "确认删除这条到期记录？",
                deleteMessage: "删除后无法恢复。",
                extraLabel: "续费一周期",
                extraTint: Color(hex: "#16A37A"),
                onExtra: {
                    viewing = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        renewing = item
                    }
                },
                onDelete: {
                    viewing = nil
                    store.deleteExpiryItem(item.id)
                },
                onEdit: {
                    viewing = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        editorBox = EditorBox(item: item)
                    }
                }
            )
        }
        .padding(22)
        .presentationDetents([.height(360)])
    }

    private func detailRow(_ k: String, _ v: String) -> some View {
        let p = store.themeStyle.palette
        return HStack {
            Text(k).font(.system(size: 13.5)).foregroundColor(p.textMuted)
            Spacer()
            Text(v).font(.system(size: 14, weight: .semibold).monospacedDigit()).foregroundColor(p.textPrimary)
        }
    }
}

private struct RenewExpirySheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let item: ExpiryItem

    @State private var priceText: String
    @State private var alsoRecordBill: Bool
    @State private var selectedAccountId: String = ""
    @State private var selectedCategoryId: String = ""

    init(item: ExpiryItem) {
        self.item = item
        _priceText = State(initialValue: item.priceCents > 0 ? LuminaFormat.centsToInput(item.priceCents) : "")
        _alsoRecordBill = State(initialValue: item.priceCents > 0)
    }

    private var nextDates: (start: String, expire: String) {
        let todayYmd = LuminaFormat.todayYmd()
        let baseStart = item.expireDate > todayYmd ? item.expireDate : todayYmd
        let totalDays = max(1, LuminaFormat.daysBetween(startYmd: item.startDate, endYmd: item.expireDate))
        let nextExp: String
        if item.durationUnit == "CUSTOM" {
            nextExp = LuminaFormat.computeExpireDate(startYmd: baseStart, value: totalDays, unit: "DAYS")
        } else {
            nextExp = LuminaFormat.computeExpireDate(startYmd: baseStart, value: max(1, item.durationValue), unit: item.durationUnit)
        }
        return (baseStart, nextExp)
    }

    private var expenseCats: [Category] {
        store.snapshot.categories.filter { $0.enabled && $0.kind == "EXPENSE" }
    }

    var body: some View {
        let dates = nextDates
        NavigationStack {
            Form {
                Section("顺延周期预览") {
                    HStack {
                        Text("当前到期")
                        Spacer()
                        Text(item.expireDate).foregroundColor(.secondary).monospacedDigit()
                    }
                    HStack {
                        Text("续费后到期")
                        Spacer()
                        Text(dates.expire).foregroundColor(Color(hex: "#16A37A")).fontWeight(.bold).monospacedDigit()
                    }
                }
                Section("续费与记账") {
                    TextField("本次续费金额（元，可选）", text: $priceText)
                        .keyboardType(.decimalPad)
                    Toggle("同步记一笔支出账单", isOn: $alsoRecordBill)
                    if alsoRecordBill {
                        if !store.snapshot.accounts.isEmpty {
                            Picker("支出账户", selection: $selectedAccountId) {
                                ForEach(store.snapshot.accounts) { acc in
                                    Text(acc.name).tag(acc.id)
                                }
                            }
                        }
                        if !expenseCats.isEmpty {
                            Picker("支出分类", selection: $selectedCategoryId) {
                                ForEach(expenseCats) { cat in
                                    Text(cat.name).tag(cat.id)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("续费一周期 · \(item.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("确认续费") {
                        let cents = LuminaFormat.parseExpressionToCents(priceText)
                        store.renewExpiryItem(
                            item,
                            newStartDate: dates.start,
                            newExpireDate: dates.expire,
                            priceCents: cents,
                            alsoRecordBill: alsoRecordBill && cents > 0,
                            billAccountId: selectedAccountId.nilIfBlank,
                            billCategoryId: selectedCategoryId.nilIfBlank
                        )
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                if selectedAccountId.isEmpty {
                    selectedAccountId = store.snapshot.accounts.first?.id ?? ""
                }
                if selectedCategoryId.isEmpty {
                    selectedCategoryId = expenseCats.first(where: { $0.name.contains("娱乐") || $0.name.contains("购物") || $0.name.contains("日用") })?.id
                        ?? expenseCats.first?.id ?? ""
                }
            }
        }
    }
}

private struct ExpiryEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: ExpiryItem?

    @State private var name: String
    @State private var itemType: String
    @State private var category: String
    @State private var startDate: Date
    @State private var durationValue: Int
    @State private var durationUnit: String
    @State private var customExpireDate: Date
    @State private var priceText: String
    @State private var note: String

    private let memCats = ["视频音乐", "云服务", "购物会员", "工具软件", "游戏权益", "健身出行", "其他"]
    private let prodCats = ["护肤美妆", "食品饮品", "药品保健", "日用消耗", "宠物用品", "其他"]

    init(editing: ExpiryItem?) {
        self.editing = editing
        if let e = editing {
            _name = State(initialValue: e.name)
            _itemType = State(initialValue: e.itemType)
            _category = State(initialValue: e.category)
            _startDate = State(initialValue: LuminaFormat.date(fromYmd: e.startDate))
            _durationValue = State(initialValue: max(1, e.durationValue))
            _durationUnit = State(initialValue: e.durationUnit)
            _customExpireDate = State(initialValue: LuminaFormat.date(fromYmd: e.expireDate))
            _priceText = State(initialValue: e.priceCents > 0 ? LuminaFormat.centsToInput(e.priceCents) : "")
            _note = State(initialValue: e.note)
        } else {
            _name = State(initialValue: "")
            _itemType = State(initialValue: "MEMBERSHIP")
            _category = State(initialValue: "视频音乐")
            _startDate = State(initialValue: Date())
            _durationValue = State(initialValue: 30)
            _durationUnit = State(initialValue: "DAYS")
            _customExpireDate = State(initialValue: Date().addingTimeInterval(86400 * 30))
            _priceText = State(initialValue: "")
            _note = State(initialValue: "")
        }
    }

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
                    let valid = t == "PRODUCT" ? prodCats : memCats
                    if !valid.contains(category) {
                        category = valid.first ?? "其他"
                    }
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
        }
    }
}
