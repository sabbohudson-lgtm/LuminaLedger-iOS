import SwiftUI
import PhotosUI
import UIKit

struct MineView: View {
    @EnvironmentObject var store: AppStore
    let onQuickAdd: (Date?, Bool) -> Void
    let onEditTransaction: (LedgerTransaction) -> Void
    let onNavigateToBudgets: () -> Void

    @State private var showProfileSheet = false
    @State private var showAccountSheet = false
    @State private var showStyleSheet = false
    @State private var showCustomBgSheet = false
    @State private var showReminderSheet = false
    @State private var showAboutAlert = false

    @State private var showStats = false
    @State private var showCalendar = false
    @State private var showCategories = false
    @State private var showLedgers = false
    @State private var ledgersInitialTab = 0

    private var companionDays: Int {
        guard let earliest = store.snapshot.transactions.map({ $0.occurredAt }).min() else { return 1 }
        return max(1, LuminaFormat.daysBetween(startYmd: LuminaFormat.ymd(fromMs: earliest), endYmd: LuminaFormat.todayYmd()) + 1)
    }

    private var isAllTime: Bool {
        store.activeLedger?.isAllTimeDisplay == true
    }

    private func monthTotals(_ ym: String) -> (exp: Int64, inc: Int64, bal: Int64) {
        let txs = store.snapshot.transactions.filter { !$0.excluded && LuminaFormat.ym(fromMs: $0.occurredAt) == ym }
        let exp = txs.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
        let inc = txs.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
        return (exp, inc, inc - exp)
    }

    private var allTimeTotals: (exp: Int64, inc: Int64, bal: Int64) {
        let txs = store.snapshot.transactions.filter { !$0.excluded }
        let exp = txs.filter { $0.txType == .expense }.reduce(Int64(0)) { $0 + $1.amountCents + $1.feeCents }
        let inc = txs.filter { $0.txType == .income }.reduce(Int64(0)) { $0 + $1.amountCents }
        return (exp, inc, inc - exp)
    }

    var body: some View {
        let p = store.themeStyle.palette
        let cur = isAllTime ? allTimeTotals : monthTotals(store.selectedMonth)
        let prev = monthTotals(LuminaFormat.shiftYm(store.selectedMonth, byMonths: -1))
        let expDeltaText = isAllTime ? "全部汇总" : LuminaFormat.momDelta(current: cur.exp, previous: prev.exp).text
        let incDeltaText = isAllTime ? "全部汇总" : LuminaFormat.momDelta(current: cur.inc, previous: prev.inc).text
        let balDeltaText = isAllTime ? "累计结余" : LuminaFormat.momDelta(current: cur.bal, previous: prev.bal).text

        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // Top Bar + Settings Gear
                    HStack {
                        Text("我的").font(.system(size: 24, weight: .bold)).foregroundColor(p.textPrimary)
                        Spacer()
                        Button { showAccountSheet = true } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(p.textPrimary)
                                .frame(width: 38, height: 38)
                                .background(p.primarySoft.opacity(0.9))
                                .clipShape(Circle())
                        }
                    }
                    .padding(.top, 6)

                    // 1. Profile Header + Companion Days Micro-Stats
                    Button { showProfileSheet = true } label: {
                        HStack(spacing: 14) {
                            profileAvatar(store.currentUser?.avatarUrl, size: 60)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 4) {
                                    Text(store.currentUser?.displayName ?? "Heynote 用户")
                                        .font(.system(size: 20, weight: .bold)).foregroundColor(p.textPrimary).lineLimit(1)
                                    Image(systemName: "chevron.right").font(.system(size: 13)).foregroundColor(p.textMuted)
                                }
                                Text(store.currentUser?.motto ?? "记录生活，遇见更好的自己")
                                    .font(.system(size: 13)).foregroundColor(p.textMuted).lineLimit(1)
                                Text("已陪伴记账 \(companionDays) 天 · 累计 \(store.snapshot.transactions.count) 笔")
                                    .font(.system(size: 11.5).monospacedDigit()).foregroundColor(p.textMuted.opacity(0.85))
                            }
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)

                    // 2. Three-Column Monthly / All-Time Overview Card
                    LuminaCard(cornerRadius: 22, padding: 14) {
                        HStack(spacing: 0) {
                            metricCol(isAllTime ? "累计支出" : "本月支出", val: LuminaFormat.yuanSpaced(cur.exp, hidden: store.hideAmounts), delta: expDeltaText, color: p.expense)
                            Divider().frame(height: 44)
                            metricCol(isAllTime ? "累计收入" : "本月收入", val: LuminaFormat.yuanSpaced(cur.inc, hidden: store.hideAmounts), delta: incDeltaText, color: p.income)
                            Divider().frame(height: 44)
                            metricCol(isAllTime ? "累计结余" : "本月结余", val: LuminaFormat.yuanSpaced(cur.bal, hidden: store.hideAmounts), delta: balDeltaText, color: p.textPrimary)
                        }
                    }

                    // 3. Common Features 4×2 Grid
                    LuminaCard(cornerRadius: 22, padding: 16) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 8) {
                                Capsule().fill(p.primary).frame(width: 4, height: 15)
                                Text("常用功能").font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary)
                            }
                            let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
                            LazyVGrid(columns: cols, spacing: 16) {
                                gridTile("记一笔", symbol: "pencil", bg: "#F1EEFF", fg: "#8B84F8") { onQuickAdd(nil, false) }
                                gridTile("账单统计", symbol: "chart.bar", bg: "#EDF2FF", fg: "#6B94F8") { showStats = true }
                                gridTile("账单日历", symbol: "calendar", bg: "#FDF2E8", fg: "#EE9E5E") { showCalendar = true }
                                gridTile("预算管理", symbol: "tag", bg: "#E7F8F4", fg: "#4EC0A6") { onNavigateToBudgets() }
                                gridTile("分类管理", symbol: "square.grid.2x2", bg: "#EDF0FF", fg: "#7787F7") { showCategories = true }
                                gridTile("多账本", symbol: "books.vertical", bg: "#F2EEFF", fg: "#937CF7") { ledgersInitialTab = 0; showLedgers = true }
                                let reqCnt = store.friendsState.incoming.count
                                gridTile(reqCnt > 0 ? "我的好友(\(reqCnt))" : "我的好友", symbol: "person.2", bg: "#EBF4FF", fg: "#669DF8") { ledgersInitialTab = 1; showLedgers = true }
                                gridTile("样式管理", symbol: "paintpalette", bg: "#FFEEF4", fg: "#F06D97") { showStyleSheet = true }
                            }
                        }
                    }

                    // 4. Settings List Card (Reminder + Custom Global BG + Haptic + About)
                    LuminaCard(cornerRadius: 22, padding: 14) {
                        VStack(spacing: 0) {
                            let activeCustomCnt = store.customReminders.filter { $0.enabled && $0.triggerAtMillis > Date.nowMs }.count
                            let remSub: String = {
                                var parts: [String] = []
                                if store.dailyReminder.enabled { parts.append("每天 \(store.dailyReminder.formattedTime)") }
                                if activeCustomCnt > 0 { parts.append("\(activeCustomCnt) 条自定义日期提醒") }
                                return parts.isEmpty ? "管理每日提醒与自定义日期提醒" : parts.joined(separator: " · ")
                            }()
                            settingsRow(
                                symbol: "bell.badge",
                                tint: Color(hex: "#EE9E5E"),
                                title: "提醒中心",
                                subtitle: remSub
                            ) { showReminderSheet = true }
                            Divider().overlay(p.cardBorder)

                            settingsRow(
                                symbol: "photo.on.rectangle.angled",
                                tint: Color(hex: "#47B596"),
                                title: "全局背景图片",
                                subtitle: store.customBgPath != nil
                                    ? "已启用自定义底图 · 柔白遮罩 \(Int((store.customBgVeilAlpha * 100).rounded()))%"
                                    : "选用相册图片作为整个 App 底部背景"
                            ) { showCustomBgSheet = true }
                            Divider().overlay(p.cardBorder)

                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(p.primary.opacity(0.12))
                                    Image(systemName: "waveform").font(.system(size: 17, weight: .semibold)).foregroundColor(p.primary)
                                }.frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("触感震动反馈").font(.system(size: 14.5, weight: .semibold)).foregroundColor(p.textPrimary)
                                    Text("滚轮吸附与记账按键细腻微震").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { store.hapticEnabled },
                                    set: { v in
                                        store.setHapticEnabled(v)
                                        if v { HapticManager.confirm(enabled: true) }
                                    }
                                ))
                                .labelsHidden()
                                .tint(p.primary)
                            }
                            .padding(.vertical, 10)
                            Divider().overlay(p.cardBorder)

                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(hex: "#FEF3C7"))
                                    Image(systemName: "doc.text.fill").font(.system(size: 17, weight: .semibold)).foregroundColor(Color(hex: "#D97706"))
                                }.frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("待报销自动记入备忘录").font(.system(size: 14.5, weight: .semibold)).foregroundColor(p.textPrimary)
                                    Text("记账勾选报销后自动写入「待报销」分类").font(.system(size: 11.5)).foregroundColor(p.textMuted)
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { store.autoReimburseMemoEnabled },
                                    set: { store.setAutoReimburseMemoEnabled($0) }
                                ))
                                .labelsHidden()
                                .tint(Color(hex: "#D97706"))
                            }
                            .padding(.vertical, 10)
                            Divider().overlay(p.cardBorder)

                            settingsRow(
                                symbol: "info.circle",
                                tint: p.primary,
                                title: "关于我们",
                                subtitle: "随手一记，记录生活"
                            ) { showAboutAlert = true }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 108)
            }
        }
        .sheet(isPresented: $showProfileSheet) { ProfileEditorSheet() }
        .sheet(isPresented: $showAccountSheet) { AccountSettingsSheet() }
        .sheet(isPresented: $showStyleSheet) { StylePickerSheet(onOpenCustomBg: { showCustomBgSheet = true }) }
        .sheet(isPresented: $showCustomBgSheet) { CustomBackgroundSheet() }
        .sheet(isPresented: $showReminderSheet) { ReminderSettingsSheet() }
        .fullScreenCover(isPresented: $showStats) { BillStatisticsView(onEditTransaction: { showStats = false; onEditTransaction($0) }) }
        .fullScreenCover(isPresented: $showCalendar) {
            BillCalendarView(
                onEditTransaction: { showCalendar = false; onEditTransaction($0) },
                onQuickAddForDate: { date, isMilkTea in showCalendar = false; onQuickAdd(date, isMilkTea) }
            )
        }
        .fullScreenCover(isPresented: $showCategories) { CategoryManagerView() }
        .fullScreenCover(isPresented: $showLedgers) { LedgersAndFriendsView(initialTab: ledgersInitialTab) }
        .alert("Heynote", isPresented: $showAboutAlert) {
            Button("好的", role: .cancel) {}
        } message: {
            Text("随手一记，记录生活")
        }
    }

    @ViewBuilder
    private func profileAvatar(_ urlStr: String?, size: CGFloat) -> some View {
        let p = store.themeStyle.palette
        if let raw = urlStr, raw.hasPrefix("http"), let url = URL(string: raw) {
            AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { p.primarySoft }
                .frame(width: size, height: size).clipShape(Circle())
        } else {
            ZStack {
                Circle().fill(LinearGradient(colors: [p.primaryLight, p.primary], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text(String((store.currentUser?.displayName ?? "记").prefix(1)))
                    .font(.system(size: size * 0.42, weight: .bold)).foregroundColor(.white)
            }.frame(width: size, height: size)
        }
    }

    private func metricCol(_ title: String, val: String, delta: String, color: Color) -> some View {
        let p = store.themeStyle.palette
        return VStack(spacing: 4) {
            Text(title).font(.system(size: 11.5)).foregroundColor(p.textMuted)
            Text(val).font(.system(size: 14, weight: .bold).monospacedDigit()).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.7)
            Text(delta).font(.system(size: 10)).foregroundColor(p.textMuted).lineLimit(1)
        }.frame(maxWidth: .infinity)
    }

    private func gridTile(_ label: String, symbol: String, bg: String, fg: String, action: @escaping () -> Void) -> some View {
        let p = store.themeStyle.palette
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            action()
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color(hex: bg))
                    Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).foregroundColor(Color(hex: fg))
                }.frame(width: 46, height: 46)
                Text(label).font(.system(size: 12, weight: .medium)).foregroundColor(p.textPrimary).lineLimit(1)
            }
        }.buttonStyle(.plain)
    }

    private func settingsRow(symbol: String, tint: Color, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        let p = store.themeStyle.palette
        return Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(tint.opacity(0.13))
                    Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundColor(tint)
                }.frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14.5, weight: .semibold)).foregroundColor(p.textPrimary)
                    Text(subtitle).font(.system(size: 11.5)).foregroundColor(p.textMuted).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13)).foregroundColor(p.textMuted)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

// MARK: - Profile Editor + ImgBB Avatar Upload

private struct ProfileEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var motto = ""
    @State private var avatarUrl: String? = nil
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var uploading = false

    var body: some View {
        NavigationStack {
            Form {
                Section("头像") {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        HStack(spacing: 14) {
                            if let raw = avatarUrl, let url = URL(string: raw) {
                                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.2) }
                                    .frame(width: 52, height: 52).clipShape(Circle())
                            } else {
                                Circle().fill(store.themeStyle.palette.primarySoft).frame(width: 52, height: 52)
                                    .overlay(Image(systemName: "person.fill").foregroundColor(store.themeStyle.palette.primary))
                            }
                            Text(uploading ? "上传头像中..." : "点击从相册更换头像")
                        }
                    }
                    .onChange(of: pickerItem) { item in
                        guard let item else { return }
                        Task {
                            uploading = true
                            if let data = try? await item.loadTransferable(type: Data.self),
                               let ui = UIImage(data: data),
                               let jpeg = ui.jpegData(compressionQuality: 0.72),
                               let url = try? await store.uploadImageBase64(jpeg.base64EncodedString()) {
                                avatarUrl = url
                            }
                            uploading = false
                        }
                    }
                }
                Section("个人资料") {
                    TextField("昵称", text: $name)
                    TextField("个性签名", text: $motto)
                }
            }
            .navigationTitle("编辑个人资料")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        Task {
                            await store.updateProfile(displayName: name, motto: motto, avatarUrl: avatarUrl)
                            dismiss()
                        }
                    }.fontWeight(.bold).disabled(uploading)
                }
            }
            .onAppear {
                name = store.currentUser?.displayName ?? ""
                motto = store.currentUser?.motto ?? ""
                avatarUrl = store.currentUser?.avatarUrl
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Account Settings (Quick Switch & Logout Only)

private struct AccountSettingsSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            List {
                if let u = store.currentUser {
                    Section("当前账号") {
                        HStack { Text("账号"); Spacer(); Text("@\(u.username.uppercased())").fontWeight(.bold) }
                        HStack { Text("昵称"); Spacer(); Text(u.displayName) }
                    }
                }
                if !store.savedAccounts.isEmpty {
                    Section("快速切换账号") {
                        ForEach(store.savedAccounts) { acc in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(acc.displayName).fontWeight(.semibold)
                                    Text("@\(acc.username.uppercased())").font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                if acc.userId == store.currentUser?.id {
                                    Text("当前").font(.caption).foregroundColor(p.primary).fontWeight(.bold)
                                } else {
                                    Button("切换") {
                                        Task { await store.switchToSavedAccount(acc); dismiss() }
                                    }
                                    .buttonStyle(.borderless)
                                    .foregroundColor(p.primary)
                                }
                            }
                        }
                    }
                }
                Section {
                    Button("退出当前账号", role: .destructive) {
                        dismiss()
                        store.logout()
                    }
                }
            }
            .navigationTitle("账号设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("关闭") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Style Picker & Global Custom Background Sheet

private struct StylePickerSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onOpenCustomBg: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("主题配色") {
                    ForEach(AppThemeStyle.allCases) { style in
                        Button {
                            store.setThemeStyle(style)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Circle().fill(style.palette.primary).frame(width: 28, height: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(style.displayName).fontWeight(.bold).foregroundColor(.primary)
                                    Text(style.subtitle).font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                if store.themeStyle == style {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(style.palette.primary)
                                }
                            }
                        }
                    }
                }
                Section("自定义全局底图") {
                    Button {
                        dismiss()
                        onOpenCustomBg()
                    } label: {
                        HStack {
                            Image(systemName: "photo.on.rectangle.angled").foregroundColor(store.themeStyle.palette.primary)
                            Text("设置全局背景图片")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("样式管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

private struct CustomBackgroundSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var pickerItem: PhotosPickerItem? = nil

    var body: some View {
        let p = store.themeStyle.palette
        NavigationStack {
            VStack(spacing: 16) {
                // Live Preview Card
                ZStack {
                    if let path = store.customBgPath, let ui = UIImage(contentsOfFile: path) {
                        Image(uiImage: ui).resizable().scaledToFill()
                        p.background.opacity(store.customBgVeilAlpha)
                    } else {
                        p.background
                    }
                    VStack(spacing: 4) {
                        Text("本月支出").font(.system(size: 11)).foregroundColor(p.textMuted)
                        Text("¥ 1,280.00").font(.system(size: 18, weight: .bold).monospacedDigit()).foregroundColor(p.textPrimary)
                    }
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(Color.white.opacity(0.88))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(p.cardBorder, lineWidth: 1))

                if store.customBgPath != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("柔白遮罩浓度").font(.system(size: 13.5, weight: .medium)).foregroundColor(p.textSecondary)
                            Spacer()
                            Text("\(Int((store.customBgVeilAlpha * 100).rounded()))%").font(.system(size: 13.5, weight: .bold)).foregroundColor(p.primary)
                        }
                        Slider(
                            value: Binding(
                                get: { store.customBgVeilAlpha },
                                set: { store.setCustomBackgroundVeil($0) }
                            ),
                            in: 0.25...0.90
                        ).tint(p.primary)
                    }
                }

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text(store.customBgPath != nil ? "更换背景图片" : "从相册选择图片")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(p.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .onChange(of: pickerItem) { item in
                    guard let item else { return }
                    Task {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let ui = UIImage(data: data),
                           let jpeg = ui.jpegData(compressionQuality: 0.85) {
                            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                            let out = docs.appendingPathComponent("custom_app_bg_\(Date.nowMs).jpg")
                            try? jpeg.write(to: out)
                            store.setCustomBackground(path: out.path)
                        }
                    }
                }

                if store.customBgPath != nil {
                    Button("恢复默认主题背景", role: .destructive) {
                        store.setCustomBackground(path: nil)
                    }
                    .font(.system(size: 14, weight: .semibold))
                }
                Spacer()
            }
            .padding(20)
            .navigationTitle("全局背景图片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Daily & Custom Date Reminder Center

private struct ReminderSettingsSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var enabled = false
    @State private var timeDate = Date()
    @State private var message = ""

    @State private var showAddCustom = false
    @State private var customTitle = ""
    @State private var customNote = ""
    @State private var customDate = Date().addingTimeInterval(3600)

    var body: some View {
        let nowMs = Date.nowMs
        NavigationStack {
            Form {
                Section("每日记账提醒") {
                    Toggle("开启每日定时提醒", isOn: $enabled)
                    if enabled {
                        DatePicker("提醒时间", selection: $timeDate, displayedComponents: .hourAndMinute)
                        TextField("提醒文案", text: $message)
                    }
                }

                Section {
                    if store.customReminders.isEmpty {
                        Text("暂无自定义日期提醒，点击下方按钮添加任意日期与时间的精准提醒")
                            .font(.caption).foregroundColor(.secondary)
                    } else {
                        ForEach(store.customReminders) { item in
                            let expired = item.triggerAtMillis <= nowMs
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(item.title).font(.system(size: 14.5, weight: .semibold))
                                        if expired {
                                            Text("已过期").font(.caption2).foregroundColor(.secondary)
                                                .padding(.horizontal, 6).padding(.vertical, 1)
                                                .background(Color(.secondarySystemBackground)).clipShape(Capsule())
                                        }
                                    }
                                    Text(LuminaFormat.reminderDateTime(fromMs: item.triggerAtMillis))
                                        .font(.caption.monospacedDigit()).foregroundColor(expired ? .secondary : store.themeStyle.palette.primary)
                                    if !item.note.isEmpty {
                                        Text(item.note).font(.caption).foregroundColor(.secondary).lineLimit(1)
                                    }
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { item.enabled },
                                    set: { _ in store.toggleCustomReminder(item) }
                                ))
                                .labelsHidden()
                                Button(role: .destructive) {
                                    store.deleteCustomReminder(item.id)
                                } label: {
                                    Image(systemName: "trash").font(.caption)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }

                    if showAddCustom {
                        VStack(alignment: .leading, spacing: 10) {
                            TextField("提醒标题（如 信用卡还款、交房租）", text: $customTitle)
                            TextField("备注内容（选填）", text: $customNote)
                            DatePicker("提醒日期与时间", selection: $customDate, displayedComponents: [.date, .hourAndMinute])
                            HStack {
                                Button("取消", role: .cancel) { showAddCustom = false }
                                    .buttonStyle(.bordered)
                                Spacer()
                                Button("添加该提醒") {
                                    let title = customTitle.trimmingCharacters(in: .whitespaces)
                                    guard !title.isEmpty else {
                                        store.showToast("请输入提醒标题", isError: true)
                                        return
                                    }
                                    store.saveCustomReminder(
                                        CustomDateReminder(
                                            id: "",
                                            title: title,
                                            note: customNote,
                                            triggerAtMillis: customDate.ms,
                                            enabled: true
                                        )
                                    )
                                    customTitle = ""
                                    customNote = ""
                                    customDate = Date().addingTimeInterval(3600)
                                    showAddCustom = false
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(store.themeStyle.palette.primary)
                            }
                        }
                        .padding(.vertical, 4)
                    } else {
                        Button {
                            customDate = Date().addingTimeInterval(3600)
                            showAddCustom = true
                        } label: {
                            Label("添加自定义日期提醒", systemImage: "plus.circle.fill")
                                .foregroundColor(store.themeStyle.palette.primary)
                        }
                    }
                } header: {
                    Text("自定义日期提醒（\(store.customReminders.count)）")
                }

                Section("通知测试") {
                    Button("立即发送测试通知（2秒后弹出）") {
                        store.sendTestNotification()
                    }
                }
            }
            .navigationTitle("提醒中心")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        let cal = Calendar.current
                        store.updateDailyReminder(
                            DailyReminderConfig(
                                enabled: enabled,
                                hour: cal.component(.hour, from: timeDate),
                                minute: cal.component(.minute, from: timeDate),
                                message: message.isEmpty ? "随手一记，记录今天的每一笔收支吧" : message
                            )
                        )
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
            .onAppear {
                enabled = store.dailyReminder.enabled
                message = store.dailyReminder.message
                var comp = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                comp.hour = store.dailyReminder.hour
                comp.minute = store.dailyReminder.minute
                if let d = Calendar.current.date(from: comp) { timeDate = d }
            }
        }
        .presentationDetents([.large])
    }
}
