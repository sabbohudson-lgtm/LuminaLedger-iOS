import SwiftUI
import PhotosUI
import UIKit

struct AssetsView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedCategory = "全部"
    @State private var viewingAsset: OwnedAsset? = nil
    @State private var editorBox: EditorBox<OwnedAsset>? = nil
    @State private var pendingDeleteId: String? = nil
    @State private var showCatMgr = false
    @State private var newCatName = ""

    private var filteredAssets: [OwnedAsset] {
        store.snapshot.ownedAssets.filter { selectedCategory == "全部" || $0.category == selectedCategory }
    }

    var body: some View {
        let p = store.themeStyle.palette
        let totalValue = filteredAssets.reduce(Int64(0)) { $0 + $1.totalValueCents }
        let totalDaily = filteredAssets.filter { $0.status != "RETIRED" }.reduce(0.0) { $0 + $1.dailyYuan }

        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    LuminaCard(cornerRadius: 22, padding: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("持有资产总价值（共 \(filteredAssets.count) 件）")
                                .font(.system(size: 12.5)).foregroundColor(p.textMuted)
                            Text(LuminaFormat.yuan(totalValue, hidden: store.hideAmounts))
                                .font(.system(size: 28, weight: .bold).monospacedDigit()).foregroundColor(p.textPrimary)
                            Text("在役日均折算 \(store.hideAmounts ? "****" : String(format: "¥%.2f / 天", totalDaily))")
                                .font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundColor(p.primary)
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["全部"] + store.assetCategories, id: \.self) { cat in
                                let active = selectedCategory == cat
                                Button { selectedCategory = cat } label: {
                                    Text(cat)
                                        .font(.system(size: 12.5, weight: active ? .bold : .medium))
                                        .foregroundColor(active ? .white : p.textSecondary)
                                        .padding(.horizontal, 13).padding(.vertical, 6)
                                        .background(active ? p.primary : p.surface)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    if filteredAssets.isEmpty {
                        LuminaCard(cornerRadius: 20, padding: 28) {
                            Text("还没有资产记录，点击右上角「+」录入手机、电脑等设备")
                                .font(.system(size: 13)).foregroundColor(p.textMuted).frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(filteredAssets) { item in
                            assetRow(item)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("我的资产")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("分类") { showCatMgr = true }
                Button { editorBox = EditorBox(item: nil) } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $viewingAsset) { asset in assetDetailSheet(asset) }
        .sheet(item: $editorBox) { box in AssetEditorSheet(editing: box.item) }
        .sheet(isPresented: $showCatMgr) { assetCategoryMgrSheet }
        .alert("确认删除这项资产？", isPresented: Binding(
            get: { pendingDeleteId != nil },
            set: { if !$0 { pendingDeleteId = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteId = nil }
            Button("确认删除", role: .destructive) {
                if let id = pendingDeleteId { store.deleteOwnedAsset(id) }
                pendingDeleteId = nil
            }
        } message: {
            Text("删除资产不会影响已记录的账单流水。")
        }
    }

    private func assetRow(_ item: OwnedAsset) -> some View {
        let p = store.themeStyle.palette
        let actions = [
            SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primarySoft, fgColor: p.primary) {
                editorBox = EditorBox(item: item)
            },
            SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expenseSoft, fgColor: p.expense) {
                pendingDeleteId = item.id
            }
        ]
        return SwipeActionCard(actions: actions, onTap: { viewingAsset = item }) {
            LuminaCard(cornerRadius: 18, padding: 14) {
                HStack(spacing: 12) {
                    assetThumb(item.imageBase64)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.name).font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary).lineLimit(1)
                            Text(statusLabel(item.status))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(item.status == "RETIRED" ? p.textMuted : p.income)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(item.status == "RETIRED" ? p.surfaceElevated : p.incomeSoft)
                                .clipShape(Capsule())
                        }
                        Text("\(item.category) · 持有 \(item.daysOwned) 天 · 购于 \(item.purchaseDate)")
                            .font(.system(size: 11.5).monospacedDigit()).foregroundColor(p.textMuted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(LuminaFormat.yuanCompact(item.totalValueCents, hidden: store.hideAmounts))
                            .font(.system(size: 15, weight: .bold).monospacedDigit()).foregroundColor(p.textPrimary)
                        Text(store.hideAmounts ? "****" : String(format: "¥%.2f/天", item.dailyYuan))
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit()).foregroundColor(p.primary)
                    }
                }
            }
        }
        .contextMenu {
            Button { editorBox = EditorBox(item: item) } label: { Label("编辑资产", systemImage: "pencil") }
            Button(role: .destructive) { pendingDeleteId = item.id } label: { Label("删除资产", systemImage: "trash") }
        }
    }

    @ViewBuilder
    private func assetThumb(_ urlOrBase64: String?) -> some View {
        let p = store.themeStyle.palette
        if let raw = urlOrBase64, raw.hasPrefix("http") {
            CachedRemoteImage(urlString: raw) {
                ZStack {
                    p.primarySoft
                    Image(systemName: "photo").foregroundColor(p.primary.opacity(0.5))
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else if let raw = urlOrBase64, !raw.isEmpty,
                  let data = Data(base64Encoded: raw.replacingOccurrences(of: "data:image/jpeg;base64,", with: "")),
                  let ui = UIImage(data: data) {
            Image(uiImage: ui).resizable().scaledToFill()
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.primarySoft)
                Image(systemName: "laptopcomputer").foregroundColor(p.primary)
            }
            .frame(width: 48, height: 48)
        }
    }

    private func statusLabel(_ raw: String) -> String {
        switch raw {
        case "IDLE": return "已闲置"
        case "RETIRED": return "已退役"
        default: return "使用中"
        }
    }

    private func assetDetailSheet(_ item: OwnedAsset) -> some View {
        let p = store.themeStyle.palette
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                assetThumb(item.imageBase64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name).font(.system(size: 19, weight: .bold)).foregroundColor(p.textPrimary)
                    Text("\(statusLabel(item.status)) · \(item.category)")
                        .font(.system(size: 12.5)).foregroundColor(p.textMuted)
                }
                Spacer()
            }
            Divider()
            ScrollView {
                VStack(spacing: 10) {
                    detailRow("购入价格", LuminaFormat.yuan(item.priceCents, hidden: store.hideAmounts))
                    detailRow("含配件总价值", LuminaFormat.yuan(item.totalValueCents, hidden: store.hideAmounts))
                    detailRow("日均成本", store.hideAmounts ? "****" : String(format: "¥%.2f / 天", item.dailyYuan))
                    detailRow("购入日期", item.purchaseDate)
                    if let exp = item.expiryDate, !exp.isEmpty { detailRow("退役日期", exp) }
                    if !item.note.isEmpty { detailRow("备注", item.note) }
                    if !item.extras.isEmpty {
                        Divider()
                        ForEach(item.extras) { ex in
                            detailRow("配件 · \(ex.name)", LuminaFormat.yuan(ex.amountCents, hidden: store.hideAmounts))
                        }
                    }
                }
            }
            DetailActionFooter(
                deleteTitle: "确认删除这项资产？",
                deleteMessage: "删除资产不会影响已记录的账单流水。",
                onDelete: {
                    viewingAsset = nil
                    store.deleteOwnedAsset(item.id)
                },
                onEdit: {
                    viewingAsset = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        editorBox = EditorBox(item: item)
                    }
                }
            )
        }
        .padding(22)
        .presentationDetents([.medium, .large])
    }

    private func detailRow(_ k: String, _ v: String) -> some View {
        let p = store.themeStyle.palette
        return HStack {
            Text(k).font(.system(size: 13.5)).foregroundColor(p.textMuted)
            Spacer()
            Text(v).font(.system(size: 14, weight: .semibold).monospacedDigit()).foregroundColor(p.textPrimary)
        }
    }

    private var assetCategoryMgrSheet: some View {
        NavigationStack {
            List {
                HStack {
                    TextField("新建资产分类", text: $newCatName)
                    Button("添加") {
                        let clean = newCatName.trimmingCharacters(in: .whitespaces)
                        guard !clean.isEmpty else { return }
                        store.saveAssetCategories(store.assetCategories + [clean])
                        newCatName = ""
                    }
                    .buttonStyle(.borderless)
                }
                ForEach(store.assetCategories, id: \.self) { c in
                    HStack {
                        Text(c)
                        Spacer()
                        if c != "其他" && store.assetCategories.count > 1 {
                            Button("删除", role: .destructive) {
                                store.saveAssetCategories(store.assetCategories.filter { $0 != c })
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .navigationTitle("资产分类管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { showCatMgr = false } } }
        }
        .presentationDetents([.medium])
    }
}

private struct AssetEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: OwnedAsset?

    @State private var name: String
    @State private var category: String
    @State private var priceText: String
    @State private var purchaseDate: Date
    @State private var status: String
    @State private var retireDate: Date
    @State private var note: String
    @State private var extras: [AssetExtraItem]
    @State private var newExtraName = ""
    @State private var newExtraCost = ""
    @State private var alsoRecordBill = false
    @State private var billAccountId = ""
    @State private var billCategoryId = ""
    @State private var photoItem: PhotosPickerItem? = nil
    @State private var uploadedImageUrl: String?
    @State private var isUploading = false

    init(editing: OwnedAsset?) {
        self.editing = editing
        if let e = editing {
            _name = State(initialValue: e.name)
            _category = State(initialValue: e.category)
            _priceText = State(initialValue: LuminaFormat.centsToInput(e.priceCents))
            _purchaseDate = State(initialValue: LuminaFormat.date(fromYmd: e.purchaseDate))
            _status = State(initialValue: e.status)
            _retireDate = State(initialValue: e.expiryDate.map { LuminaFormat.date(fromYmd: $0) } ?? Date())
            _note = State(initialValue: e.note)
            _extras = State(initialValue: e.extras)
            _uploadedImageUrl = State(initialValue: e.imageBase64)
        } else {
            _name = State(initialValue: "")
            _category = State(initialValue: "电子设备")
            _priceText = State(initialValue: "")
            _purchaseDate = State(initialValue: Date())
            _status = State(initialValue: "IN_USE")
            _retireDate = State(initialValue: Date())
            _note = State(initialValue: "")
            _extras = State(initialValue: [])
            _uploadedImageUrl = State(initialValue: nil)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("资产名称（如 MacBook Pro、iPhone）", text: $name)
                    TextField("购入价格（元）", text: $priceText).keyboardType(.decimalPad)
                    Picker("资产分类", selection: $category) {
                        ForEach(store.assetCategories, id: \.self) { Text($0).tag($0) }
                    }
                    DatePicker("购入日期", selection: $purchaseDate, displayedComponents: .date)
                    Picker("当前状态", selection: $status) {
                        Text("使用中").tag("IN_USE")
                        Text("已闲置").tag("IDLE")
                        Text("已退役").tag("RETIRED")
                    }.pickerStyle(.segmented)
                    if status == "RETIRED" {
                        DatePicker("退役日期", selection: $retireDate, displayedComponents: .date)
                    }
                    TextField("备注（选填）", text: $note)
                }

                Section("资产图片（选填，上传后自动缓存本地）") {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        HStack {
                            Image(systemName: "photo")
                            Text(isUploading ? "正在上传..." : (uploadedImageUrl != nil ? "已上传图片 · 点击更换" : "从相册选择照片"))
                        }
                    }
                    .onChange(of: photoItem) { item in
                        guard let item else { return }
                        Task {
                            isUploading = true
                            if let data = try? await item.loadTransferable(type: Data.self),
                               let ui = UIImage(data: data),
                               let jpeg = ui.jpegData(compressionQuality: 0.72) {
                                let b64 = jpeg.base64EncodedString()
                                if let remote = try? await store.uploadImageBase64(b64) {
                                    LocalImageCache.shared.store(data: jpeg, forKey: remote)
                                    uploadedImageUrl = remote
                                }
                            }
                            isUploading = false
                        }
                    }
                }

                Section("附加配件 / 维修费用") {
                    ForEach(extras) { ex in
                        HStack {
                            Text(ex.name)
                            Spacer()
                            Text(LuminaFormat.yuan(ex.amountCents)).monospacedDigit()
                        }
                    }
                    .onDelete { idx in extras.remove(atOffsets: idx) }
                    HStack {
                        TextField("配件名", text: $newExtraName)
                        TextField("金额", text: $newExtraCost).keyboardType(.decimalPad).frame(width: 80)
                        Button("加") {
                            let c = Int64(((Double(newExtraCost) ?? 0) * 100).rounded())
                            guard !newExtraName.trimmingCharacters(in: .whitespaces).isEmpty, c > 0 else { return }
                            extras.append(AssetExtraItem(name: newExtraName.trimmingCharacters(in: .whitespaces), amountCents: c))
                            newExtraName = ""; newExtraCost = ""
                        }
                        .buttonStyle(.borderless)
                    }
                }

                if editing == nil {
                    Section("同步记账（独立存储，删账单不影响资产）") {
                        Toggle("同步记入一笔支出账单", isOn: $alsoRecordBill)
                        if alsoRecordBill {
                            Picker("记账账户", selection: $billAccountId) {
                                ForEach(store.snapshot.accounts) { a in Text(a.name).tag(a.id) }
                            }
                            Picker("支出分类", selection: $billCategoryId) {
                                ForEach(store.snapshot.categories.filter { $0.kind == "EXPENSE" && $0.enabled }) { c in
                                    Text(c.name).tag(c.id)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(editing != nil ? "编辑资产" : "新增资产")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let cents = Int64(((Double(priceText) ?? 0) * 100).rounded())
                        guard !name.trimmingCharacters(in: .whitespaces).isEmpty, cents > 0 else { return }
                        let row = OwnedAsset(
                            id: editing?.id ?? "",
                            ledgerId: store.activeLedgerId,
                            ownerTag: editing?.ownerTag ?? "我",
                            name: name,
                            category: category,
                            priceCents: cents,
                            purchaseDate: LuminaFormat.ymd(from: purchaseDate),
                            expiryDate: status == "RETIRED" ? LuminaFormat.ymd(from: retireDate) : nil,
                            status: status,
                            extrasJson: OwnedAsset.encodeExtras(extras),
                            imageBase64: uploadedImageUrl ?? editing?.imageBase64,
                            note: note,
                            createdBy: editing?.createdBy,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveOwnedAsset(row, alsoRecordBill: alsoRecordBill, billAccountId: billAccountId, billCategoryId: billCategoryId)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                if editing == nil {
                    if !store.assetCategories.contains(category) {
                        category = store.assetCategories.first ?? "电子设备"
                    }
                    if billAccountId.isEmpty { billAccountId = store.snapshot.accounts.first?.id ?? "" }
                    if billCategoryId.isEmpty {
                        billCategoryId = store.snapshot.categories.first(where: { $0.kind == "EXPENSE" && $0.enabled })?.id ?? ""
                    }
                }
            }
        }
    }
}
