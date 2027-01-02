import SwiftUI

// MARK: - 纪念日（公历 / 农历跨年精准倒计时 + 提前 X 天 Y 小时本地通知提醒 + 左滑菜单）

struct AnniversariesView: View {
    @EnvironmentObject var store: AppStore
    @State private var viewing: AnniversaryItem? = nil
    @State private var editorBox: EditorBox<AnniversaryItem>? = nil
    @State private var pendingDeleteId: String? = nil

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if store.snapshot.anniversaries.isEmpty {
                        LuminaCard(cornerRadius: 20, padding: 28) {
                            Text("还没有纪念日，点右上角「+」记录生日、纪念日与倒数日")
                                .font(.system(size: 13)).foregroundColor(p.textMuted).frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(store.snapshot.anniversaries) { item in
                            anniversaryRow(item)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("纪念日")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editorBox = EditorBox(item: nil) } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $viewing) { item in anniversaryDetailSheet(item) }
        .sheet(item: $editorBox) { box in AnniversaryEditorSheet(editing: box.item) }
        .alert("确认删除这条纪念日？", isPresented: Binding(
            get: { pendingDeleteId != nil },
            set: { if !$0 { pendingDeleteId = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteId = nil }
            Button("确认删除", role: .destructive) {
                if let id = pendingDeleteId { store.deleteAnniversary(id) }
                pendingDeleteId = nil
            }
        } message: {
            Text("删除后相关定时提醒也会一并取消。")
        }
    }

    private func anniversaryRow(_ item: AnniversaryItem) -> some View {
        let p = store.themeStyle.palette
        let cd = LunarCalendarHelper.computeCountdown(for: item)
        let accent = Color(hex: item.colorHex)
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
                HStack(spacing: 12) {
                    CategoryIconBadge(iconKey: "favorite", color: accent, size: 42)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.title).font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary)
                            if item.isPinned == 1 {
                                Text("置顶").font(.system(size: 10, weight: .semibold)).foregroundColor(accent)
                                    .padding(.horizontal, 6).padding(.vertical, 2).background(accent.opacity(0.14)).clipShape(Capsule())
                            }
                        }
                        let sub = item.isLunar != 0
                            ? "\(cd.dateLabel) · 公历 \(cd.nextSolarLabel)"
                            : "\(item.category) · \(cd.dateLabel)"
                        Text(item.reminderAt != nil ? "\(sub) · 已设提醒" : sub)
                            .font(.system(size: 12)).foregroundColor(p.textMuted).lineLimit(1)
                    }
                    Spacer()
                    Text(cd.badgeText)
                        .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                        .foregroundColor(accent)
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .background(accent.opacity(0.14))
                        .clipShape(Capsule())
                }
            }
        }
        .contextMenu {
            Button { editorBox = EditorBox(item: item) } label: { Label("编辑", systemImage: "pencil") }
            Button(role: .destructive) { pendingDeleteId = item.id } label: { Label("删除", systemImage: "trash") }
        }
    }

    private func anniversaryDetailSheet(_ item: AnniversaryItem) -> some View {
        let p = store.themeStyle.palette
        let cd = LunarCalendarHelper.computeCountdown(for: item)
        let accent = Color(hex: item.colorHex)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(item.title).font(.system(size: 19, weight: .bold)).foregroundColor(p.textPrimary)
                Spacer()
                Text(cd.badgeText)
                    .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                    .foregroundColor(accent)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(accent.opacity(0.14)).clipShape(Capsule())
            }
            Divider()
            detailRow("类型", item.isLunar == 1 ? "农历 · \(item.category)" : item.category)
            detailRow("纪念日期", cd.dateLabel)
            detailRow("下次公历", cd.nextSolarLabel)
            if let rem = item.reminderAt {
                let lead = LunarCalendarHelper.formatAdvanceLabel(days: item.remindDaysBefore, hours: item.remindHoursBefore)
                detailRow("精准提醒", "\(LuminaFormat.reminderDateTime(fromMs: rem))（\(lead)）")
            } else {
                detailRow("精准提醒", "未开启")
            }
            if !item.note.isEmpty { detailRow("备注", item.note) }
            Spacer()
            DetailActionFooter(
                deleteTitle: "确认删除这条纪念日？",
                deleteMessage: "删除后相关定时提醒也会一并取消。",
                onDelete: {
                    viewing = nil
                    store.deleteAnniversary(item.id)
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

private struct AnniversaryEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: AnniversaryItem?

    @State private var title: String
    @State private var category: String
    @State private var isLunar: Bool
    @State private var solarDate: Date
    @State private var lunarYear: Int
    @State private var lunarMonth: Int
    @State private var lunarDay: Int
    @State private var repeatYearly: Bool
    @State private var isPinned: Bool
    @State private var enableReminder: Bool
    @State private var remindDaysBefore: Int
    @State private var remindHoursBefore: Int
    @State private var remindBaseHour: Int
    @State private var remindBaseMinute: Int
    @State private var note: String

    private let cats = ["生日", "纪念日", "节日", "倒数日"]

    init(editing: AnniversaryItem?) {
        self.editing = editing
        let now = Date()
        let curLunarY = LunarCalendarHelper.currentLunarYear(for: now)
        if let e = editing {
            _title = State(initialValue: e.title)
            _category = State(initialValue: e.category)
            _isLunar = State(initialValue: e.isLunar == 1)
            let sd = LunarCalendarHelper.safeSolarDate(year: e.year, month: e.month, day: e.day)
            _solarDate = State(initialValue: sd)
            _lunarYear = State(initialValue: e.year)
            _lunarMonth = State(initialValue: e.month)
            _lunarDay = State(initialValue: e.day)
            _repeatYearly = State(initialValue: e.repeatYearly == 1)
            _isPinned = State(initialValue: e.isPinned == 1)
            _enableReminder = State(initialValue: e.reminderAt != nil)
            _remindDaysBefore = State(initialValue: max(0, e.remindDaysBefore))
            _remindHoursBefore = State(initialValue: min(23, max(0, e.remindHoursBefore)))
            if let rem = e.reminderAt {
                let leadSec = TimeInterval(max(0, e.remindDaysBefore) * 86400 + max(0, e.remindHoursBefore) * 3600)
                let baseDt = Date(ms: rem).addingTimeInterval(leadSec)
                let bc = Calendar.current.dateComponents([.hour, .minute], from: baseDt)
                _remindBaseHour = State(initialValue: bc.hour ?? 9)
                _remindBaseMinute = State(initialValue: bc.minute ?? 0)
            } else {
                _remindBaseHour = State(initialValue: 9)
                _remindBaseMinute = State(initialValue: 0)
            }
            _note = State(initialValue: e.note)
        } else {
            _title = State(initialValue: "")
            _category = State(initialValue: "纪念日")
            _isLunar = State(initialValue: false)
            _solarDate = State(initialValue: now)
            _lunarYear = State(initialValue: curLunarY)
            _lunarMonth = State(initialValue: 1)
            _lunarDay = State(initialValue: 1)
            _repeatYearly = State(initialValue: true)
            _isPinned = State(initialValue: false)
            _enableReminder = State(initialValue: false)
            _remindDaysBefore = State(initialValue: 1)
            _remindHoursBefore = State(initialValue: 0)
            _remindBaseHour = State(initialValue: 9)
            _remindBaseMinute = State(initialValue: 0)
            _note = State(initialValue: "")
        }
    }

    private var previewYmd: (y: Int, m: Int, d: Int) {
        let cal = Calendar.current
        if isLunar { return (lunarYear, lunarMonth, lunarDay) }
        return (cal.component(.year, from: solarDate), cal.component(.month, from: solarDate), cal.component(.day, from: solarDate))
    }

    private var previewCountdown: AnniversaryCountdown {
        let t = previewYmd
        let dummy = AnniversaryItem(
            id: "preview", userId: "", title: title, category: category,
            isLunar: isLunar ? 1 : 0, year: t.y, month: t.m, day: t.d,
            isLeapMonth: 0, repeatYearly: repeatYearly ? 1 : 0, isPinned: 0
        )
        return LunarCalendarHelper.computeCountdown(for: dummy)
    }

    private var computedReminderMs: Int64? {
        guard enableReminder else { return nil }
        let t = previewYmd
        return LunarCalendarHelper.computeReminderTriggerMs(
            isLunar: isLunar,
            year: t.y,
            month: t.m,
            day: t.d,
            isLeap: false,
            repeatYearly: repeatYearly,
            daysBefore: remindDaysBefore,
            hoursBefore: remindHoursBefore,
            baseHour: remindBaseHour,
            baseMinute: remindBaseMinute
        )
    }

    var body: some View {
        let p = store.themeStyle.palette
        let cd = previewCountdown
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("标题（如 妈妈生日、结婚纪念日）", text: $title)
                    Picker("类型", selection: $category) {
                        ForEach(cats, id: \.self) { Text($0).tag($0) }
                    }.pickerStyle(.segmented)
                }

                Section("日期设置") {
                    Toggle("按农历计算", isOn: $isLunar)
                    if isLunar {
                        Picker("农历年", selection: $lunarYear) {
                            ForEach(1940...2050, id: \.self) { Text("\($0)年").tag($0) }
                        }
                        Picker("农历月", selection: $lunarMonth) {
                            ForEach(1...12, id: \.self) { m in Text(LunarCalendarHelper.monthNames[m - 1]).tag(m) }
                        }
                        Picker("农历日", selection: $lunarDay) {
                            ForEach(1...30, id: \.self) { d in Text(LunarCalendarHelper.dayNames[d - 1]).tag(d) }
                        }
                    } else {
                        DatePicker("日期", selection: $solarDate, displayedComponents: .date)
                    }
                    Text("\(cd.dateLabel) · 下次公历 \(cd.nextSolarLabel)（\(cd.badgeText)）")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundColor(p.primary)
                    Toggle("每年重复提醒", isOn: $repeatYearly)
                    Toggle("置顶展示", isOn: $isPinned)
                }

                Section("精准提前提醒") {
                    Toggle("开启精准提醒", isOn: $enableReminder)
                    if enableReminder {
                        HStack(spacing: 6) {
                            ForEach([(0, "当天"), (1, "提前1天"), (3, "提前3天"), (7, "提前7天")], id: \.0) { pair in
                                let sel = remindDaysBefore == pair.0 && remindHoursBefore == 0
                                Button {
                                    remindDaysBefore = pair.0
                                    remindHoursBefore = 0
                                } label: {
                                    Text(pair.1)
                                        .font(.system(size: 11.5, weight: sel ? .bold : .medium))
                                        .foregroundColor(sel ? .white : p.textSecondary)
                                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                                        .background(sel ? p.primary : p.surfaceElevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Stepper("提前天数：\(remindDaysBefore) 天", value: $remindDaysBefore, in: 0...30)
                        Stepper("提前小时：\(remindHoursBefore) 小时", value: $remindHoursBefore, in: 0...23)
                        Stepper(String(format: "当天基准时刻：%02d:%02d", remindBaseHour, remindBaseMinute), value: $remindBaseHour, in: 0...23)
                        if let trig = computedReminderMs {
                            let lead = LunarCalendarHelper.formatAdvanceLabel(days: remindDaysBefore, hours: remindHoursBefore)
                            Text("将于 \(LuminaFormat.reminderDateTime(fromMs: trig)) 准时提醒（\(lead)）")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundColor(p.primary)
                        }
                    }
                }

                Section("备注") {
                    TextField("备注（选填）", text: $note)
                }
            }
            .navigationTitle(editing != nil ? "编辑纪念日" : "新增纪念日")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        let t = previewYmd
                        let row = AnniversaryItem(
                            id: editing?.id ?? "",
                            userId: store.currentUser?.id ?? "",
                            title: title,
                            category: category,
                            isLunar: isLunar ? 1 : 0,
                            year: t.y,
                            month: t.m,
                            day: t.d,
                            isLeapMonth: 0,
                            repeatYearly: repeatYearly ? 1 : 0,
                            isPinned: isPinned ? 1 : 0,
                            colorHex: editing?.colorHex ?? "#DC6E94",
                            note: note,
                            reminderAt: computedReminderMs,
                            remindDaysBefore: enableReminder ? remindDaysBefore : 0,
                            remindHoursBefore: enableReminder ? remindHoursBefore : 0,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveAnniversary(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
        }
    }
}

// MARK: - 备忘录（待报销/已报销联动 + 标签筛选 + 左滑菜单 + 精准提醒通知）

struct MemosView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedTag = "全部"
    @State private var viewing: MemoItem? = nil
    @State private var editorBox: EditorBox<MemoItem>? = nil
    @State private var pendingDeleteId: String? = nil
    @State private var pendingReimburseId: String? = nil
    @State private var shareFileURL: URL? = nil
    @State private var showShareSheet = false

    private let tags = ["全部", "待报销", "已报销", "随记", "待办", "灵感", "购物", "工作"]

    private var filteredMemos: [MemoItem] {
        store.snapshot.memos.filter { selectedTag == "全部" || $0.tag == selectedTag }
    }

    private var pendingReimburseRows: [ReimburseReportFormatter.Row] {
        let pendingMemos = store.snapshot.memos.filter { $0.tag == "待报销" }
        return ReimburseReportFormatter.buildRows(
            pendingMemos: pendingMemos,
            transactions: store.snapshot.transactions,
            categories: store.snapshot.categories
        )
    }

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(tags, id: \.self) { t in
                                let active = selectedTag == t
                                Button { selectedTag = t } label: {
                                    Text(t)
                                        .font(.system(size: 12.5, weight: active ? .bold : .medium))
                                        .foregroundColor(active ? .white : p.textSecondary)
                                        .padding(.horizontal, 13).padding(.vertical, 6)
                                        .background(active ? p.primary : p.surface)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    if selectedTag == "待报销" {
                        reimburseSummaryCard
                    }

                    if filteredMemos.isEmpty {
                        LuminaCard(cornerRadius: 20, padding: 28) {
                            Text("还没有备忘录，点击右上角「+」随时记下灵感与待办")
                                .font(.system(size: 13)).foregroundColor(p.textMuted).frame(maxWidth: .infinity)
                        }
                    } else {
                        ForEach(filteredMemos) { memo in
                            memoRow(memo)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("备忘录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editorBox = EditorBox(item: nil) } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $viewing) { m in memoDetailSheet(m) }
        .sheet(item: $editorBox) { box in MemoEditorSheet(editing: box.item) }
        .sheet(isPresented: $showShareSheet) {
            if let url = shareFileURL {
                ShareSheetView(items: [url])
            }
        }
        .confirmationDialog("确认已完成报销？", isPresented: Binding(
            get: { pendingReimburseId != nil },
            set: { if !$0 { pendingReimburseId = nil } }
        ), titleVisibility: .visible) {
            Button("仅改状态，不改账单统计") {
                if let id = pendingReimburseId { store.markMemoReimbursed(id, excludeFromStats: false) }
                pendingReimburseId = nil
            }
            Button("标记已报销并设为「不入账」") {
                if let id = pendingReimburseId { store.markMemoReimbursed(id, excludeFromStats: true) }
                pendingReimburseId = nil
            }
            Button("取消", role: .cancel) { pendingReimburseId = nil }
        } message: {
            Text("该备忘将自动归类到「已报销」分类。「不入账」会同时回滚关联账单的收支统计与账户余额。")
        }
        .alert("确认删除这条备忘录？", isPresented: Binding(
            get: { pendingDeleteId != nil },
            set: { if !$0 { pendingDeleteId = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteId = nil }
            Button("确认删除", role: .destructive) {
                if let id = pendingDeleteId { store.deleteMemo(id) }
                pendingDeleteId = nil
            }
        } message: {
            Text("删除后无法恢复。")
        }
    }

    private var reimburseSummaryCard: some View {
        let p = store.themeStyle.palette
        let rows = pendingReimburseRows
        let totalCents = rows.reduce(Int64(0)) { $0 + $1.amountCents }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color(hex: "#D97706"))
                    Text("待报销汇总（\(rows.count) 笔）")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(p.textPrimary)
                }
                Spacer()
                Text(LuminaFormat.yuanSpaced(totalCents, hidden: store.hideAmounts))
                    .font(.system(size: 15, weight: .bold).monospacedDigit())
                    .foregroundColor(Color(hex: "#D97706"))
            }
            HStack(spacing: 8) {
                Button {
                    let txt = ReimburseReportFormatter.formatTxt(rows: rows)
                    UIPasteboard.general.string = txt
                    HapticManager.confirm(enabled: store.hapticEnabled)
                    store.showToast("已复制待报销汇总清单", durationSec: 1.1)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.doc").font(.system(size: 12.5, weight: .semibold))
                        Text("一键复制汇总").font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundColor(Color(hex: "#B45309"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.85))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color(hex: "#E58A2F").opacity(0.4), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .disabled(rows.isEmpty)
                .buttonStyle(.plain)

                Button {
                    exportPendingReimburseTxt(rows: rows)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 12.5, weight: .bold))
                        Text("导出 .txt 文件").font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color(hex: "#E58A2F"))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .disabled(rows.isEmpty)
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Color(hex: "#FFF8EB"))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(hex: "#E58A2F").opacity(0.28), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func exportPendingReimburseTxt(rows: [ReimburseReportFormatter.Row]) {
        let txt = ReimburseReportFormatter.formatTxt(rows: rows)
        let dateTag = LuminaFormat.todayYmd().replacingOccurrences(of: "-", with: "")
        let fileName = "Heynote_待报销汇总_\(dateTag).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(Data(txt.utf8))
        do {
            try data.write(to: url, options: .atomic)
            shareFileURL = url
            showShareSheet = true
        } catch {
            store.showToast("导出失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func tagColors(for tag: String) -> (fg: Color, bg: Color) {
        switch tag {
        case "待报销": return (Color(hex: "#D97706"), Color(hex: "#FEF3C7"))
        case "已报销": return (Color(hex: "#16A37A"), Color(hex: "#E4F6EE"))
        default: return (Color(hex: "#D49046"), Color(hex: "#FEF3DC"))
        }
    }

    private func memoRow(_ memo: MemoItem) -> some View {
        let p = store.themeStyle.palette
        let tc = tagColors(for: memo.tag)
        var actions: [SwipeRowAction] = []
        if memo.tag == "待报销" {
            actions.append(SwipeRowAction(label: "已报销", symbol: "checkmark.seal", bgColor: Color(hex: "#E4F6EE"), fgColor: Color(hex: "#16A37A")) {
                pendingReimburseId = memo.id
            })
        }
        actions.append(SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primarySoft, fgColor: p.primary) {
            editorBox = EditorBox(item: memo)
        })
        actions.append(SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expenseSoft, fgColor: p.expense) {
            pendingDeleteId = memo.id
        })

        return SwipeActionCard(actions: actions, onTap: { viewing = memo }) {
            LuminaCard(cornerRadius: 18, padding: 15) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(memo.title.isEmpty ? "未命名备忘" : memo.title)
                            .font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary).lineLimit(1)
                        Spacer()
                        Text(memo.tag)
                            .font(.system(size: 11, weight: .semibold)).foregroundColor(tc.fg)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(tc.bg).clipShape(Capsule())
                    }
                    if !memo.content.isEmpty {
                        Text(memo.content)
                            .font(.system(size: 13)).foregroundColor(p.textSecondary)
                            .lineLimit(3)
                    }
                    HStack {
                        Text(LuminaFormat.dotDateHour(fromMs: memo.updatedAt))
                            .font(.system(size: 11).monospacedDigit()).foregroundColor(p.textMuted)
                        if let rem = memo.reminderAt {
                            Text("· 提醒 \(LuminaFormat.reminderDateTime(fromMs: rem))")
                                .font(.system(size: 11).monospacedDigit()).foregroundColor(p.primary)
                        }
                    }
                }
            }
        }
        .contextMenu {
            if memo.tag == "待报销" {
                Button { pendingReimburseId = memo.id } label: { Label("确认已报销", systemImage: "checkmark.seal") }
            }
            Button { editorBox = EditorBox(item: memo) } label: { Label("编辑", systemImage: "pencil") }
            Button(role: .destructive) { pendingDeleteId = memo.id } label: { Label("删除", systemImage: "trash") }
        }
    }

    private func memoDetailSheet(_ m: MemoItem) -> some View {
        let p = store.themeStyle.palette
        let tc = tagColors(for: m.tag)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(m.title.isEmpty ? "备忘详情" : m.title)
                    .font(.system(size: 19, weight: .bold)).foregroundColor(p.textPrimary).lineLimit(2)
                Spacer()
                Text(m.tag).font(.system(size: 12, weight: .semibold)).foregroundColor(tc.fg)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(tc.bg).clipShape(Capsule())
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(m.content.isEmpty ? "（无正文内容）" : m.content)
                        .font(.system(size: 15)).foregroundColor(p.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                    HStack {
                        Text("更新时间").font(.system(size: 13)).foregroundColor(p.textMuted)
                        Spacer()
                        Text(LuminaFormat.dotDateHour(fromMs: m.updatedAt)).font(.system(size: 13).monospacedDigit()).foregroundColor(p.textSecondary)
                    }
                    if let rem = m.reminderAt {
                        HStack {
                            Text("定时提醒").font(.system(size: 13)).foregroundColor(p.textMuted)
                            Spacer()
                            Text(LuminaFormat.reminderDateTime(fromMs: rem)).font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundColor(p.primary)
                        }
                    }
                }
            }
            DetailActionFooter(
                deleteTitle: "确认删除这条备忘录？",
                deleteMessage: "删除后无法恢复。",
                reimburseLabel: m.tag == "待报销" ? "已报销" : nil,
                onReimburse: m.tag == "待报销" ? { excludeFromStats in
                    viewing = nil
                    store.markMemoReimbursed(m.id, excludeFromStats: excludeFromStats)
                } : nil,
                onDelete: {
                    viewing = nil
                    store.deleteMemo(m.id)
                },
                onEdit: {
                    viewing = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        editorBox = EditorBox(item: m)
                    }
                }
            )
        }
        .padding(22)
        .presentationDetents([.medium, .large])
    }
}

private struct MemoEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: MemoItem?

    @State private var title: String
    @State private var content: String
    @State private var tag: String
    @State private var isPinned: Bool
    @State private var enableReminder: Bool
    @State private var reminderDate: Date

    private let tags = ["随记", "待报销", "已报销", "待办", "灵感", "购物", "工作"]

    init(editing: MemoItem?) {
        self.editing = editing
        if let e = editing {
            _title = State(initialValue: e.title)
            _content = State(initialValue: e.content)
            _tag = State(initialValue: e.tag)
            _isPinned = State(initialValue: e.isPinned == 1)
            _enableReminder = State(initialValue: e.reminderAt != nil)
            _reminderDate = State(initialValue: e.reminderAt.map { Date(ms: $0) } ?? Date().addingTimeInterval(3600))
        } else {
            _title = State(initialValue: "")
            _content = State(initialValue: "")
            _tag = State(initialValue: "随记")
            _isPinned = State(initialValue: false)
            _enableReminder = State(initialValue: false)
            _reminderDate = State(initialValue: Date().addingTimeInterval(3600))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("标题（选填）", text: $title)
                Picker("分类标签", selection: $tag) {
                    ForEach(tags, id: \.self) { Text($0).tag($0) }
                }
                TextEditor(text: $content).frame(minHeight: 140)
                Toggle("置顶", isOn: $isPinned)
                Toggle("开启精准时间提醒", isOn: $enableReminder)
                if enableReminder {
                    DatePicker("提醒时间", selection: $reminderDate, displayedComponents: [.date, .hourAndMinute])
                }
            }
            .navigationTitle(editing != nil ? "编辑备忘录" : "新建备忘录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        guard !title.trimmingCharacters(in: .whitespaces).isEmpty || !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        let row = MemoItem(
                            id: editing?.id ?? "",
                            userId: store.currentUser?.id ?? "",
                            title: title,
                            content: content,
                            tag: tag,
                            colorHex: editing?.colorHex ?? "#FFFDF8",
                            isPinned: isPinned ? 1 : 0,
                            reminderAt: enableReminder ? reminderDate.ms : nil,
                            linkedTxId: editing?.linkedTxId,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveMemo(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
        }
    }
}
