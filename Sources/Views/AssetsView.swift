import SwiftUI
import PhotosUI
import UIKit

struct AssetsView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedCategory = "全部"
    @State private var viewingAsset: OwnedAsset? = nil
    @State private var editingAsset: OwnedAsset? = nil
    @State private var showEditor = false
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
                    // Summary Hero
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

                    // Category Filter Chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["全部"] + store.assetCategories, id: \.self) { cat in
                                let active = selectedCategory == cat
                                Button {
                                    selectedCategory = cat
                                } label: {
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
                            Button { viewingAsset = item } label: {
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
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { editingAsset = item; showEditor = true } label: { Label("编辑资产", systemImage: "pencil") }
                                Button(role: .destructive) { store.deleteOwnedAsset(item.id) } label: { Label("删除资产", systemImage: "trash") }
                            }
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
                Button {
                    editingAsset = nil
                    showEditor = true
                } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $viewingAsset) { asset in assetDetailSheet(asset) }
        .sheet(isPresented: $showEditor) { AssetEditorSheet(editing: editingAsset) }
        .sheet(isPresented: $showCatMgr) { assetCategoryMgrSheet }
    }

    @ViewBuilder
    private func assetThumb(_ urlOrBase64: String?) -> some View {
        let p = store.themeStyle.palette
        if let raw = urlOrBase64, raw.hasPrefix("http"), let url = URL(string: raw) {
            AsyncImage(url: url) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                p.primarySoft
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
        return NavigationStack {
            List {
                Section {
                    HStack { Text("购入价格"); Spacer(); Text(LuminaFormat.yuan(item.priceCents, hidden: store.hideAmounts)).monospacedDigit() }
                    HStack { Text("含配件总价值"); Spacer(); Text(LuminaFormat.yuan(item.totalValueCents, hidden: store.hideAmounts)).fontWeight(.bold).monospacedDigit() }
                    HStack { Text("日均成本"); Spacer(); Text(String(format: "¥%.2f / 天", item.dailyYuan)).foregroundColor(p.primary).fontWeight(.bold).monospacedDigit() }
                    HStack { Text("购入日期"); Spacer(); Text(item.purchaseDate).monospacedDigit() }
                    if let exp = item.expiryDate, !exp.isEmpty {
                        HStack { Text("退役日期"); Spacer(); Text(exp).monospacedDigit() }
                    }
                    HStack { Text("状态 / 分类"); Spacer(); Text("\(statusLabel(item.status)) · \(item.category)") }
                    if !item.note.isEmpty { HStack { Text("备注"); Spacer(); Text(item.note) } }
                }
                if !item.extras.isEmpty {
                    Section("附加配件/维修费用") {
                        ForEach(item.extras) { ex in
                            HStack {
                                Text(ex.name)
                                Spacer()
                                Text(LuminaFormat.yuan(ex.amountCents)).monospacedDigit()
                            }
                        }
                    }
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("删除", role: .destructive) {
                        viewingAsset = nil
                        store.deleteOwnedAsset(item.id)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") {
                        viewingAsset = nil
                        editingAsset = item
                        showEditor = true
                    }.fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium, .large])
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

    @State private var name = ""
    @State private var category = "电子设备"
    @State private var priceText = ""
    @State private var purchaseDate = Date()
    @State private var status = "IN_USE"
    @State private var retireDate = Date()
    @State private var note = ""
    @State private var extras: [AssetExtraItem] = []
    @State private var newExtraName = ""
    @State private var newExtraCost = ""
    @State private var alsoRecordBill = false
    @State private var billAccountId = ""
    @State private var billCategoryId = ""
    @State private var photoItem: PhotosPickerItem? = nil
    @State private var uploadedImageUrl: String? = nil
    @State private var isUploading = false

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

                Section("资产图片（选填，上传至图床同步）") {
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
                if let e = editing {
                    name = e.name; category = e.category; priceText = LuminaFormat.centsToInput(e.priceCents)
                    purchaseDate = LuminaFormat.date(fromYmd: e.purchaseDate); status = e.status
                    if let exp = e.expiryDate { retireDate = LuminaFormat.date(fromYmd: exp) }
                    note = e.note; extras = e.extras; uploadedImageUrl = e.imageBase64
                } else {
                    category = store.assetCategories.first ?? "电子设备"
                    billAccountId = store.snapshot.accounts.first?.id ?? ""
                    billCategoryId = store.snapshot.categories.first(where: { $0.kind == "EXPENSE" && $0.enabled })?.id ?? ""
                }
            }
        }
    }
}
