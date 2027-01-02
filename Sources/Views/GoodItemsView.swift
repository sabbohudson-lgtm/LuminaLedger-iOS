import SwiftUI

struct GoodItemsView: View {
    @EnvironmentObject var store: AppStore

    @State private var searchText = ""
    @State private var selectedCategory = "全部"
    @State private var selectedChannel = "全部"
    @State private var minRating = 0 // 0 = 全部, 5 = 5星, 4 = 4星+

    @State private var viewing: GoodItem? = nil
    @State private var repurchasing: GoodItem? = nil
    @State private var showImportFromBill = false
    @State private var editorBox: EditorBox<GoodItem>? = nil
    @State private var pendingDeleteId: String? = nil
    @State private var showTagManager = false

    private let accent = Color(hex: "#D97559")
    private let accentSoft = Color(hex: "#FDECE6")

    private var filteredItems: [GoodItem] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return store.snapshot.goodItems.filter { item in
            if selectedCategory != "全部" && item.category != selectedCategory { return false }
            if selectedChannel != "全部" && item.channel != selectedChannel { return false }
            if minRating > 0 && item.rating < minRating { return false }
            if !q.isEmpty {
                let hay = "\(item.name) \(item.brand) \(item.shop) \(item.channel) \(item.category) \(item.note)".lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }

    private var totalPieces: Int {
        filteredItems.reduce(0) { $0 + max(1, $1.quantity) }
    }

    private var totalValueCents: Int64 {
        filteredItems.reduce(Int64(0)) { $0 + $1.priceCents * Int64(max(1, $1.quantity)) }
    }

    private var fiveStarCount: Int {
        filteredItems.filter { $0.rating >= 5 }.count
    }

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    // 1. Hero Summary Card
                    LuminaCard(cornerRadius: 22, padding: 16) {
                        HStack(spacing: 0) {
                            statCol("收录好物", value: "\(filteredItems.count) 款", color: accent)
                            Divider().frame(height: 36)
                            statCol("累计件数", value: "\(totalPieces) 件", color: p.textPrimary)
                            Divider().frame(height: 36)
                            statCol("五星必囤", value: "\(fiveStarCount) 款", color: Color(hex: "#F59E0B"))
                            Divider().frame(height: 36)
                            statCol("估算总价", value: LuminaFormat.yuanCompact(totalValueCents, hidden: store.hideAmounts), color: p.primary)
                        }
                    }

                    // 2. Search Bar
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundColor(p.textMuted)
                        TextField("搜索名称、品牌、店铺、渠道或备注...", text: $searchText)
                            .font(.system(size: 13.5))
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundColor(p.textMuted)
                            }
                        }
                    }
                    .padding(.horizontal, 12).frame(height: 40)
                    .background(p.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.cardBorder, lineWidth: 1))

                    // 3. Category & Channel & Star Filters
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(["全部"] + store.goodItemCategories, id: \.self) { cat in
                                filterPill(cat, active: selectedCategory == cat, activeColor: accent) {
                                    selectedCategory = cat
                                }
                            }
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(["全部"] + store.goodItemChannels, id: \.self) { ch in
                                filterPill(ch, active: selectedChannel == ch, activeColor: p.primary) {
                                    selectedChannel = ch
                                }
                            }
                            Divider().frame(height: 16)
                            filterPill("全部星级", active: minRating == 0, activeColor: Color(hex: "#F59E0B")) { minRating = 0 }
                            filterPill("5星必囤", active: minRating == 5, activeColor: Color(hex: "#F59E0B")) { minRating = 5 }
                            filterPill("4星+", active: minRating == 4, activeColor: Color(hex: "#F59E0B")) { minRating = 4 }
                        }
                    }

                    // 4. Items List
                    if filteredItems.isEmpty {
                        LuminaCard(cornerRadius: 20, padding: 28) {
                            VStack(spacing: 6) {
                                Text(store.snapshot.goodItems.isEmpty ? "好物清单空空如也" : "没有符合筛选条件的好物")
                                    .font(.system(size: 14, weight: .semibold)).foregroundColor(p.textSecondary)
                                Text("点击右上角「+」记录生活中好用的宝藏物品")
                                    .font(.system(size: 12)).foregroundColor(p.textMuted)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(filteredItems) { item in
                            goodItemRow(item)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .refreshable {
                await store.syncNow(forceFullPull: false, silent: false)
            }
        }
        .onAppear {
            Task { await store.syncNow(forceFullPull: false, silent: true) }
        }
        .navigationTitle("好物清单")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showImportFromBill = true } label: { Image(systemName: "doc.text.magnifyingglass") }
                Button { showTagManager = true } label: { Image(systemName: "tag") }
                Button { editorBox = EditorBox(item: nil) } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $viewing) { item in detailSheet(item) }
        .sheet(item: $repurchasing) { item in RepurchaseGoodSheet(item: item) }
        .sheet(isPresented: $showImportFromBill) {
            ImportGoodFromTxSheet { draft in
                showImportFromBill = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                    editorBox = EditorBox(item: draft)
                }
            }
        }
        .sheet(item: $editorBox) { box in GoodItemEditorSheet(editing: box.item) }
        .alert("确认删除这件好物？", isPresented: Binding(
            get: { pendingDeleteId != nil },
            set: { if !$0 { pendingDeleteId = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteId = nil }
            Button("确认删除", role: .destructive) {
                if let id = pendingDeleteId { store.deleteGoodItem(id) }
                pendingDeleteId = nil
            }
        } message: {
            Text("删除后无法恢复。")
        }
        .sheet(isPresented: $showTagManager) {
            GoodItemTagsManagerSheet(
                onDeletedCategory: { deleted in
                    if selectedCategory == deleted { selectedCategory = "全部" }
                },
                onDeletedChannel: { deleted in
                    if selectedChannel == deleted { selectedChannel = "全部" }
                }
            )
        }
    }

    private func statCol(_ title: String, value: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.system(size: 11)).foregroundColor(store.themeStyle.palette.textMuted)
            Text(value).font(.system(size: 13.5, weight: .bold).monospacedDigit()).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth: .infinity)
    }

    private func filterPill(_ title: String, active: Bool, activeColor: Color, action: @escaping () -> Void) -> some View {
        let p = store.themeStyle.palette
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            action()
        } label: {
            Text(title)
                .font(.system(size: 12, weight: active ? .bold : .medium))
                .foregroundColor(active ? .white : p.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(active ? activeColor : p.surface)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func tagChip(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5)
            .background(bg)
            .clipShape(Capsule())
    }

    private func starRow(rating: Int, size: CGFloat) -> some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: i <= rating ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundColor(i <= rating ? Color(hex: "#F59E0B") : Color(hex: "#D1D5DB"))
            }
        }
    }

    private func goodItemRow(_ item: GoodItem) -> some View {
        let p = store.themeStyle.palette
        let actions = [
            SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primarySoft, fgColor: p.primary) {
                editorBox = EditorBox(item: item)
            },
            SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expenseSoft, fgColor: p.expense) {
                pendingDeleteId = item.id
            }
        ]
        return SwipeActionCard(actions: actions, onTap: { viewing = item }) {
            LuminaCard(cornerRadius: 18, padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(item.name)
                                    .font(.system(size: 15.5, weight: .bold))
                                    .foregroundColor(p.textPrimary)
                                    .lineLimit(1)
                                if !item.brand.isEmpty {
                                    Text(item.brand)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(accent)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(accentSoft)
                                        .clipShape(Capsule())
                                }
                            }
                            starRow(rating: item.rating, size: 11.5)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(LuminaFormat.yuan(item.priceCents, hidden: store.hideAmounts))
                                .font(.system(size: 15.5, weight: .bold).monospacedDigit())
                                .foregroundColor(p.textPrimary)
                            Text("×\(item.quantity)")
                                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                                .foregroundColor(p.textMuted)
                        }
                    }

                    HStack(spacing: 6) {
                        tagChip(item.category, fg: p.primary, bg: p.primarySoft)
                        tagChip(item.channel, fg: Color(hex: "#2FA37E"), bg: Color(hex: "#E4F6EE"))
                        if !item.shop.isEmpty {
                            Text(item.shop)
                                .font(.system(size: 11))
                                .foregroundColor(p.textMuted)
                                .lineLimit(1)
                        }
                        Spacer()
                    }

                    HStack(spacing: 6) {
                        Text("上次购买 \(item.effectiveLastPurchaseDate.replacingOccurrences(of: "-", with: ".")) · 距今 \(item.daysSinceLastPurchase) 天")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundColor(p.textMuted)
                        Spacer()
                        if item.repurchaseCount > 0 {
                            tagChip("已复购 \(item.repurchaseCount) 次", fg: Color(hex: "#16A37A"), bg: Color(hex: "#E4F6EE"))
                        }
                    }

                    if !item.note.isEmpty {
                        Text(item.note)
                            .font(.system(size: 12.5))
                            .foregroundColor(p.textSecondary)
                            .lineLimit(2)
                    }
                }
            }
        }
        .contextMenu {
            Button { editorBox = EditorBox(item: item) } label: { Label("编辑好物", systemImage: "pencil") }
            Button(role: .destructive) { pendingDeleteId = item.id } label: { Label("删除好物", systemImage: "trash") }
        }
    }

    private func detailSheet(_ item: GoodItem) -> some View {
        let p = store.themeStyle.palette
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name).font(.system(size: 20, weight: .bold)).foregroundColor(p.textPrimary)
                    starRow(rating: item.rating, size: 15)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(LuminaFormat.yuan(item.priceCents, hidden: store.hideAmounts))
                        .font(.system(size: 20, weight: .bold).monospacedDigit()).foregroundColor(accent)
                    Text("数量：\(item.quantity) 件").font(.system(size: 12)).foregroundColor(p.textMuted)
                }
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    infoRow("品牌", item.brand.isEmpty ? "未填写" : item.brand)
                    infoRow("品类", item.category)
                    infoRow("购买渠道", item.channel)
                    infoRow("购买店铺", item.shop.isEmpty ? "未填写" : item.shop)
                    infoRow("总计估算", LuminaFormat.yuan(item.priceCents * Int64(max(1, item.quantity)), hidden: store.hideAmounts))
                    infoRow("上次购买", "\(item.effectiveLastPurchaseDate.replacingOccurrences(of: "-", with: "."))（距今 \(item.daysSinceLastPurchase) 天）")
                    infoRow("复购次数", item.repurchaseCount > 0 ? "已复购 \(item.repurchaseCount) 次" : "首次购入")
                    infoRow("更新时间", LuminaFormat.dotDateHour(fromMs: item.updatedAt))
                    if !item.note.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("使用体验与备注").font(.system(size: 12.5)).foregroundColor(p.textMuted)
                            Text(item.note).font(.system(size: 14)).foregroundColor(p.textPrimary)
                        }
                        .padding(.top, 4)
                    }
                }
            }
            DetailActionFooter(
                deleteTitle: "确认删除这件好物？",
                deleteMessage: "删除后无法恢复。",
                extraLabel: "复购 +1",
                extraTint: Color(hex: "#16A37A"),
                onExtra: {
                    viewing = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        repurchasing = item
                    }
                },
                onDelete: {
                    viewing = nil
                    store.deleteGoodItem(item.id)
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
        .presentationDetents([.medium, .large])
    }

    private func infoRow(_ k: String, _ v: String) -> some View {
        let p = store.themeStyle.palette
        return HStack {
            Text(k).font(.system(size: 13.5)).foregroundColor(p.textMuted)
            Spacer()
            Text(v).font(.system(size: 14, weight: .semibold).monospacedDigit()).foregroundColor(p.textPrimary)
        }
    }
}

private struct GoodItemEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: GoodItem?

    @State private var name: String
    @State private var brand: String
    @State private var channel: String
    @State private var customChannelInput = ""
    @State private var shop: String
    @State private var priceText: String
    @State private var category: String
    @State private var customCategoryInput = ""
    @State private var quantity: Int
    @State private var quantityText: String
    @State private var rating: Int
    @State private var note: String
    @State private var lastPurchaseDate: Date
    @State private var repurchaseCount: Int

    init(editing: GoodItem?) {
        self.editing = editing
        if let e = editing {
            _name = State(initialValue: e.name)
            _brand = State(initialValue: e.brand)
            _channel = State(initialValue: e.channel)
            _shop = State(initialValue: e.shop)
            _priceText = State(initialValue: e.priceCents > 0 ? LuminaFormat.centsToInput(e.priceCents) : "")
            _category = State(initialValue: e.category)
            let q = max(1, e.quantity)
            _quantity = State(initialValue: q)
            _quantityText = State(initialValue: "\(q)")
            _rating = State(initialValue: min(5, max(1, e.rating)))
            _note = State(initialValue: e.note)
            _lastPurchaseDate = State(initialValue: LuminaFormat.date(fromYmd: e.effectiveLastPurchaseDate))
            _repurchaseCount = State(initialValue: max(0, e.repurchaseCount))
        } else {
            _name = State(initialValue: "")
            _brand = State(initialValue: "")
            _channel = State(initialValue: "淘宝")
            _shop = State(initialValue: "")
            _priceText = State(initialValue: "")
            _category = State(initialValue: "日用")
            _quantity = State(initialValue: 1)
            _quantityText = State(initialValue: "1")
            _rating = State(initialValue: 5)
            _note = State(initialValue: "")
            _lastPurchaseDate = State(initialValue: Date())
            _repurchaseCount = State(initialValue: 0)
        }
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            Form {
                Section("物品信息") {
                    TextField("物品名称（必填，如 保温杯、护手霜）", text: $name)
                    TextField("品牌（选填）", text: $brand)
                    TextField("购买店铺（选填）", text: $shop)
                    TextField("单价（元，选填）", text: $priceText).keyboardType(.decimalPad)
                }

                Section("购买渠道") {
                    Picker("选择渠道", selection: $channel) {
                        ForEach(store.goodItemChannels, id: \.self) { Text($0).tag($0) }
                    }
                    HStack {
                        TextField("新增自定义渠道...", text: $customChannelInput)
                        Button("添加") {
                            let clean = customChannelInput.trimmingCharacters(in: .whitespaces)
                            guard !clean.isEmpty else { return }
                            store.saveGoodItemChannels(store.goodItemChannels + [clean])
                            channel = clean
                            customChannelInput = ""
                        }
                        .buttonStyle(.borderless)
                        .foregroundColor(p.primary)
                    }
                }

                Section("品类分类") {
                    Picker("选择品类", selection: $category) {
                        ForEach(store.goodItemCategories, id: \.self) { Text($0).tag($0) }
                    }
                    HStack {
                        TextField("新增自定义品类...", text: $customCategoryInput)
                        Button("添加") {
                            let clean = customCategoryInput.trimmingCharacters(in: .whitespaces)
                            guard !clean.isEmpty else { return }
                            store.saveGoodItemCategories(store.goodItemCategories + [clean])
                            category = clean
                            customCategoryInput = ""
                        }
                        .buttonStyle(.borderless)
                        .foregroundColor(p.primary)
                    }
                }

                Section("数量与好用等级") {
                    HStack {
                        Text("数量")
                        Spacer()
                        Button {
                            quantity = max(1, quantity - 1)
                            quantityText = "\(quantity)"
                        } label: {
                            Image(systemName: "minus.circle.fill").font(.title3).foregroundColor(p.primary)
                        }.buttonStyle(.borderless)
                        TextField("1", text: $quantityText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 56)
                            .onChange(of: quantityText) { val in
                                if let n = Int(val), n >= 1 { quantity = min(999, n) }
                            }
                        Button {
                            quantity = min(999, quantity + 1)
                            quantityText = "\(quantity)"
                        } label: {
                            Image(systemName: "plus.circle.fill").font(.title3).foregroundColor(p.primary)
                        }.buttonStyle(.borderless)
                    }

                    HStack {
                        Text("好用等级")
                        Spacer()
                        HStack(spacing: 6) {
                            ForEach(1...5, id: \.self) { i in
                                Button {
                                    HapticManager.keyTap(enabled: store.hapticEnabled)
                                    rating = i
                                } label: {
                                    Image(systemName: i <= rating ? "star.fill" : "star")
                                        .font(.system(size: 22))
                                        .foregroundColor(i <= rating ? Color(hex: "#F59E0B") : Color(hex: "#D1D5DB"))
                                }.buttonStyle(.borderless)
                            }
                        }
                    }
                }

                Section("复购追踪") {
                    DatePicker("上次购买日期", selection: $lastPurchaseDate, displayedComponents: .date)
                    Stepper("已复购次数：\(repurchaseCount) 次", value: $repurchaseCount, in: 0...999)
                }

                Section("使用感受 / 备注") {
                    TextEditor(text: $note).frame(minHeight: 90)
                }
            }
            .navigationTitle((editing != nil && !(editing?.id.isEmpty ?? true)) ? "编辑好物" : "记录好物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let cleanName = name.trimmingCharacters(in: .whitespaces)
                        guard !cleanName.isEmpty else {
                            store.showToast("请填写物品名称", isError: true)
                            return
                        }
                        let priceCents = Int64(((Double(priceText) ?? 0) * 100).rounded())
                        let finalQty = max(1, Int(quantityText) ?? quantity)
                        let row = GoodItem(
                            id: editing?.id ?? "",
                            userId: store.currentUser?.id ?? "",
                            name: cleanName,
                            brand: brand,
                            channel: channel,
                            shop: shop,
                            priceCents: max(0, priceCents),
                            category: category,
                            quantity: finalQty,
                            rating: rating,
                            note: note,
                            lastPurchasedAt: LuminaFormat.ymd(from: lastPurchaseDate),
                            repurchaseCount: max(0, repurchaseCount),
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveGoodItem(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                if let e = editing {
                    if !store.goodItemChannels.contains(e.channel) {
                        store.saveGoodItemChannels(store.goodItemChannels + [e.channel])
                    }
                    if !store.goodItemCategories.contains(e.category) {
                        store.saveGoodItemCategories(store.goodItemCategories + [e.category])
                    }
                } else {
                    if !store.goodItemChannels.contains(channel) {
                        channel = store.goodItemChannels.first ?? "淘宝"
                    }
                    if !store.goodItemCategories.contains(category) {
                        category = store.goodItemCategories.first ?? "日用"
                    }
                }
            }
        }
    }
}

private struct RepurchaseGoodSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let item: GoodItem

    @State private var alsoRecordBill: Bool
    @State private var selectedAccountId = ""
    @State private var selectedCategoryId = ""

    init(item: GoodItem) {
        self.item = item
        _alsoRecordBill = State(initialValue: item.priceCents > 0)
    }

    private var expenseCats: [Category] {
        store.snapshot.categories.filter { $0.enabled && $0.kind == "EXPENSE" }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("复购概览") {
                    HStack {
                        Text("物品名称")
                        Spacer()
                        Text(item.name).fontWeight(.semibold)
                    }
                    HStack {
                        Text("复购次数")
                        Spacer()
                        Text("\(item.repurchaseCount) → \(item.repurchaseCount + 1) 次").foregroundColor(Color(hex: "#16A37A")).fontWeight(.bold)
                    }
                    HStack {
                        Text("上次购买更新为")
                        Spacer()
                        Text(LuminaFormat.todayYmd()).foregroundColor(.secondary).monospacedDigit()
                    }
                }
                if item.priceCents > 0 {
                    Section("同步记账") {
                        Toggle("同步记一笔支出（\(LuminaFormat.yuan(item.priceCents))）", isOn: $alsoRecordBill)
                        if alsoRecordBill {
                            if !store.snapshot.accounts.isEmpty {
                                Picker("支出账户", selection: $selectedAccountId) {
                                    ForEach(store.snapshot.accounts) { acc in Text(acc.name).tag(acc.id) }
                                }
                            }
                            if !expenseCats.isEmpty {
                                Picker("支出分类", selection: $selectedCategoryId) {
                                    ForEach(expenseCats) { cat in Text(cat.name).tag(cat.id) }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("复购 +1")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("确认复购") {
                        store.repurchaseGoodItem(
                            item,
                            alsoRecordBill: alsoRecordBill && item.priceCents > 0,
                            billAccountId: selectedAccountId.nilIfBlank,
                            billCategoryId: selectedCategoryId.nilIfBlank
                        )
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                if selectedAccountId.isEmpty { selectedAccountId = store.snapshot.accounts.first?.id ?? "" }
                if selectedCategoryId.isEmpty {
                    selectedCategoryId = expenseCats.first(where: { $0.name.contains("购物") || $0.name.contains("日用") })?.id
                        ?? expenseCats.first?.id ?? ""
                }
            }
        }
    }
}

private struct ImportGoodFromTxSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onPickDraft: (GoodItem) -> Void

    @State private var query = ""

    private var catMap: [String: Category] {
        Dictionary(uniqueKeysWithValues: store.snapshot.categories.map { ($0.id, $0) })
    }

    private var candidates: [LedgerTransaction] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return store.snapshot.transactions
            .filter { $0.txType == .expense && $0.deletedAt == nil }
            .filter { tx in
                if q.isEmpty { return true }
                let cn = tx.categoryId.flatMap { catMap[$0]?.name }?.lowercased() ?? ""
                return tx.note.lowercased().contains(q) || cn.contains(q)
            }
            .sorted { $0.occurredAt > $1.occurredAt }
            .prefix(40)
            .map { $0 }
    }

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            List {
                Section {
                    TextField("搜索账单备注或分类...", text: $query)
                }
                if candidates.isEmpty {
                    Text("没有找到可导入的支出账单").foregroundColor(p.textMuted)
                } else {
                    ForEach(candidates) { tx in
                        let catName = tx.categoryId.flatMap { catMap[$0]?.name } ?? "日用"
                        let title = tx.note.isEmpty ? catName : tx.note
                        let dateStr = LuminaFormat.ymd(fromMs: tx.occurredAt)
                        Button {
                            let matchedCat = store.goodItemCategories.first(where: { catName.contains($0) || $0.contains(String(catName.prefix(2))) })
                                ?? store.goodItemCategories.first ?? "日用"
                            let draft = GoodItem(
                                id: "",
                                userId: store.currentUser?.id ?? "",
                                name: String(title.prefix(24)),
                                channel: store.goodItemChannels.first ?? "淘宝",
                                priceCents: tx.amountCents,
                                category: matchedCat,
                                quantity: 1,
                                rating: 5,
                                note: tx.note.isEmpty ? "来自账单：\(catName)" : "来自账单：\(catName) · \(tx.note)",
                                lastPurchasedAt: dateStr,
                                repurchaseCount: 0
                            )
                            onPickDraft(draft)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(title).font(.system(size: 14.5, weight: .semibold)).foregroundColor(p.textPrimary).lineLimit(1)
                                    Text("\(dateStr.replacingOccurrences(of: "-", with: ".")) · \(catName)")
                                        .font(.system(size: 11.5).monospacedDigit()).foregroundColor(p.textMuted)
                                }
                                Spacer()
                                Text(LuminaFormat.yuan(tx.amountCents, hidden: store.hideAmounts))
                                    .font(.system(size: 14.5, weight: .bold).monospacedDigit())
                                    .foregroundColor(Color(hex: "#D97559"))
                            }
                        }
                    }
                }
            }
            .navigationTitle("从支出账单导入好物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("关闭") { dismiss() } }
            }
        }
    }
}

private struct GoodItemTagsManagerSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onDeletedCategory: (String) -> Void
    let onDeletedChannel: (String) -> Void

    @State private var newCategory = ""
    @State private var newChannel = ""

    var body: some View {
        NavigationStack {
            List {
                Section("品类管理（点击删除自定义品类）") {
                    HStack {
                        TextField("新增品类（如 护肤、母婴）", text: $newCategory)
                        Button("添加") {
                            let c = newCategory.trimmingCharacters(in: .whitespaces)
                            guard !c.isEmpty else { return }
                            store.saveGoodItemCategories(store.goodItemCategories + [c])
                            newCategory = ""
                        }.buttonStyle(.borderless).fontWeight(.bold)
                    }
                    ForEach(store.goodItemCategories, id: \.self) { cat in
                        HStack {
                            Text(cat)
                            Spacer()
                            if cat != "其他" {
                                Button("删除", role: .destructive) {
                                    store.saveGoodItemCategories(store.goodItemCategories.filter { $0 != cat })
                                    onDeletedCategory(cat)
                                }.buttonStyle(.borderless).font(.caption)
                            } else {
                                Text("固定").font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                }

                Section("渠道管理（点击删除自定义渠道）") {
                    HStack {
                        TextField("新增渠道（如 小红书、山姆）", text: $newChannel)
                        Button("添加") {
                            let c = newChannel.trimmingCharacters(in: .whitespaces)
                            guard !c.isEmpty else { return }
                            store.saveGoodItemChannels(store.goodItemChannels + [c])
                            newChannel = ""
                        }.buttonStyle(.borderless).fontWeight(.bold)
                    }
                    ForEach(store.goodItemChannels, id: \.self) { ch in
                        HStack {
                            Text(ch)
                            Spacer()
                            if ch != "其他" {
                                Button("删除", role: .destructive) {
                                    store.saveGoodItemChannels(store.goodItemChannels.filter { $0 != ch })
                                    onDeletedChannel(ch)
                                }.buttonStyle(.borderless).font(.caption)
                            } else {
                                Text("固定").font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("管理品类与渠道")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
        }
    }
}
