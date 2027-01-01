import SwiftUI

struct GoodItemsView: View {
    @EnvironmentObject var store: AppStore

    @State private var searchText = ""
    @State private var selectedCategory = "全部"
    @State private var selectedChannel = "全部"
    @State private var minRating = 0 // 0 = 全部, 5 = 5星, 4 = 4星+

    @State private var viewing: GoodItem? = nil
    @State private var editing: GoodItem? = nil
    @State private var showEditor = false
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
                            Button { viewing = item } label: {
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

                                        if !item.note.isEmpty {
                                            Text(item.note)
                                                .font(.system(size: 12.5))
                                                .foregroundColor(p.textSecondary)
                                                .lineLimit(2)
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { editing = item; showEditor = true } label: { Label("编辑好物", systemImage: "pencil") }
                                Button(role: .destructive) { store.deleteGoodItem(item.id) } label: { Label("删除好物", systemImage: "trash") }
                            }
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
                Button { showTagManager = true } label: { Image(systemName: "tag") }
                Button { editing = nil; showEditor = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $viewing) { item in detailSheet(item) }
        .sheet(isPresented: $showEditor) { GoodItemEditorSheet(editing: editing) }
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

    private func detailSheet(_ item: GoodItem) -> some View {
        let p = store.themeStyle.palette
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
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
                    infoRow("品牌", item.brand.isEmpty ? "未填写" : item.brand)
                    infoRow("品类", item.category)
                    infoRow("购买渠道", item.channel)
                    infoRow("购买店铺", item.shop.isEmpty ? "未填写" : item.shop)
                    infoRow("总计估算", LuminaFormat.yuan(item.priceCents * Int64(max(1, item.quantity)), hidden: store.hideAmounts))
                    infoRow("更新时间", LuminaFormat.dotDateHour(fromMs: item.updatedAt))
                    if !item.note.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("使用体验与备注").font(.system(size: 12.5)).foregroundColor(p.textMuted)
                            Text(item.note).font(.system(size: 14)).foregroundColor(p.textPrimary)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(20)
            }
            .navigationTitle("好物详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("删除", role: .destructive) { viewing = nil; store.deleteGoodItem(item.id) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") { viewing = nil; editing = item; showEditor = true }.fontWeight(.bold)
                }
            }
        }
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

    @State private var name = ""
    @State private var brand = ""
    @State private var channel = "淘宝"
    @State private var customChannelInput = ""
    @State private var shop = ""
    @State private var priceText = ""
    @State private var category = "日用"
    @State private var customCategoryInput = ""
    @State private var quantity = 1
    @State private var quantityText = "1"
    @State private var rating = 5
    @State private var note = ""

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

                Section("使用感受 / 备注") {
                    TextEditor(text: $note).frame(minHeight: 90)
                }
            }
            .navigationTitle(editing != nil ? "编辑好物" : "记录好物")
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
                    name = e.name
                    brand = e.brand
                    channel = e.channel
                    if !store.goodItemChannels.contains(e.channel) {
                        store.saveGoodItemChannels(store.goodItemChannels + [e.channel])
                    }
                    shop = e.shop
                    priceText = e.priceCents > 0 ? LuminaFormat.centsToInput(e.priceCents) : ""
                    category = e.category
                    if !store.goodItemCategories.contains(e.category) {
                        store.saveGoodItemCategories(store.goodItemCategories + [e.category])
                    }
                    quantity = max(1, e.quantity)
                    quantityText = "\(quantity)"
                    rating = e.rating
                    note = e.note
                } else {
                    channel = store.goodItemChannels.first ?? "淘宝"
                    category = store.goodItemCategories.first ?? "日用"
                }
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
