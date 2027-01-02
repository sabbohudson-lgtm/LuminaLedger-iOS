import SwiftUI

private struct TimelinePreset: Identifiable {
    let id: String
    let title: String
    let category: String
    let colorHex: String
    let symbol: String
    let bgHex: String
}

private let timelinePresets: [TimelinePreset] = [
    TimelinePreset(id: "coding", title: "工作编码", category: "工作", colorHex: "#9B51E0", symbol: "laptopcomputer", bgHex: "#E7F1FE"),
    TimelinePreset(id: "fitness", title: "运动健身", category: "健康", colorHex: "#F2994A", symbol: "figure.run", bgHex: "#FFF1E2"),
    TimelinePreset(id: "nap", title: "午睡小憩", category: "生活", colorHex: "#5A98F8", symbol: "moon.zzz", bgHex: "#E9F2FF"),
    TimelinePreset(id: "water", title: "喝水打卡", category: "个人", colorHex: "#2F9EB2", symbol: "drop", bgHex: "#E6F6F9"),
    TimelinePreset(id: "meal", title: "用餐美食", category: "生活", colorHex: "#EB9B54", symbol: "fork.knife", bgHex: "#FEF4E6"),
    TimelinePreset(id: "study", title: "专注学习", category: "学习", colorHex: "#7B7AF7", symbol: "book", bgHex: "#EEEEFE"),
    TimelinePreset(id: "commute", title: "通勤出行", category: "个人", colorHex: "#2FB895", symbol: "tram", bgHex: "#E6F8F2"),
    TimelinePreset(id: "relax", title: "休闲娱乐", category: "娱乐", colorHex: "#F06D97", symbol: "headphones", bgHex: "#FFEEF4")
]

struct LuminaTimelineView: View {
    @EnvironmentObject var store: AppStore
    @State private var activeTab = 0 // 0 = 日历时间线, 1 = 待办任务
    @State private var selectedDate = Date()
    @State private var showDateJump = false

    // Live timer
    @State private var timerTitle: String? = nil
    @State private var timerCategory = "工作"
    @State private var timerIconKey = "coding"
    @State private var timerColorHex = "#9B51E0"
    @State private var timerStartHm = "09:00"
    @State private var timerStartDate = Date()

    @State private var viewingEvent: TimelineEvent? = nil
    @State private var eventEditorBox: EditorBox<TimelineEvent>? = nil
    @State private var isBackfillMode = false
    @State private var pendingDeleteEvent: TimelineEvent? = nil

    @State private var viewingTodo: TodoTask? = nil
    @State private var todoEditorBox: EditorBox<TodoTask>? = nil
    @State private var pendingDeleteTodo: TodoTask? = nil
    @State private var showCompletedTodos = false

    private var weekDates: [Date] {
        let cal = Calendar.current
        let wd = cal.component(.weekday, from: selectedDate) // 1 = Sun .. 7 = Sat
        let sunday = cal.date(byAdding: .day, value: -(wd - 1), to: cal.startOfDay(for: selectedDate)) ?? selectedDate
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: sunday) }
    }

    var body: some View {
        let p = store.themeStyle.palette
        LuminaBackdrop {
            ZStack(alignment: .bottom) {
                if activeTab == 0 {
                    calendarTimelineBody
                } else {
                    todoTasksBody
                }

                // Bottom Floating Dock: [待办 | 日历] + Floating '+' Button
                HStack {
                    Spacer().frame(width: 52)
                    Spacer()
                    HStack(spacing: 4) {
                        dockTabBtn(title: "待办", symbol: "checklist", idx: 1)
                        dockTabBtn(title: "日历", symbol: "calendar", idx: 0)
                    }
                    .padding(5)
                    .background(p.surface.opacity(0.96))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(p.cardBorder, lineWidth: 0.9))
                    .shadow(color: p.cardShadow.opacity(0.14), radius: 12, y: 6)
                    Spacer()
                    Button {
                        HapticManager.keyTap(enabled: store.hapticEnabled)
                        if activeTab == 0 {
                            isBackfillMode = false; eventEditorBox = EditorBox(item: nil)
                        } else {
                            todoEditorBox = EditorBox(item: nil)
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(p.primary)
                            .frame(width: 52, height: 52)
                            .background(p.surface.opacity(0.98))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(p.primary.opacity(0.25), lineWidth: 1))
                            .shadow(color: p.primary.opacity(0.22), radius: 12, y: 6)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 10)
            }
        }
        .navigationTitle(activeTab == 0 ? "时间线" : "待办任务")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showDateJump) {
            VStack {
                DatePicker("选择日期", selection: $selectedDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding()
                Button("完成") { showDateJump = false }.fontWeight(.bold).padding(.bottom)
            }.presentationDetents([.medium])
        }
        .sheet(item: $viewingEvent) { ev in eventDetailSheet(ev) }
        .sheet(item: $eventEditorBox) { box in
            TimelineEventEditorSheet(
                editing: box.item,
                defaultDate: selectedDate,
                isBackfill: isBackfillMode,
                canStartTimer: box.item == nil && timerTitle == nil,
                onStartTimer: { t, cat, icon, hex in
                    timerTitle = t; timerCategory = cat; timerIconKey = icon; timerColorHex = hex
                    timerStartHm = LuminaFormat.currentHm(); timerStartDate = Date()
                    eventEditorBox = nil
                }
            )
        }
        .sheet(item: $viewingTodo) { task in
            TodoDetailSheet(task: task, onEdit: {
                viewingTodo = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                    todoEditorBox = EditorBox(item: task)
                }
            })
        }
        .sheet(item: $todoEditorBox) { box in TodoTaskEditorSheet(editing: box.item) }
        .alert("确认删除这条时间线？", isPresented: Binding(
            get: { pendingDeleteEvent != nil },
            set: { if !$0 { pendingDeleteEvent = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteEvent = nil }
            Button("确认删除", role: .destructive) {
                if let ev = pendingDeleteEvent { store.deleteTimelineEvent(ev.id) }
                pendingDeleteEvent = nil
            }
        } message: {
            Text("删除后无法恢复，确定要继续吗？")
        }
        .alert("确认删除这条待办任务？", isPresented: Binding(
            get: { pendingDeleteTodo != nil },
            set: { if !$0 { pendingDeleteTodo = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDeleteTodo = nil }
            Button("确认删除", role: .destructive) {
                if let t = pendingDeleteTodo { store.deleteTodoTask(t.id) }
                pendingDeleteTodo = nil
            }
        } message: {
            Text("删除后该任务及子任务将被移除。")
        }
    }

    private func dockTabBtn(title: String, symbol: String, idx: Int) -> some View {
        let p = store.themeStyle.palette
        let active = activeTab == idx
        return Button {
            HapticManager.keyTap(enabled: store.hapticEnabled)
            activeTab = idx
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                Text(title).font(.system(size: 13, weight: active ? .bold : .medium))
            }
            .foregroundColor(active ? p.primary : p.textMuted)
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(active ? p.primarySoft : .clear)
            .clipShape(Capsule())
        }
    }

    // MARK: - View 0: Calendar Timeline

    private var calendarTimelineBody: some View {
        let p = store.themeStyle.palette
        let cal = Calendar.current
        let selYmd = LuminaFormat.ymd(from: selectedDate)
        let todayYmd = LuminaFormat.todayYmd()
        let byDate = Dictionary(grouping: store.snapshot.timelineEvents, by: { $0.eventDate })
        let dayEvents = (byDate[selYmd] ?? []).sorted { $0.startTime < $1.startTime }
        let weekHeaders = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

        return VStack(spacing: 10) {
            // Top Month Pill + Today Pill
            HStack {
                Button { showDateJump = true } label: {
                    HStack(spacing: 4) {
                        Text("\(cal.component(.year, from: selectedDate))年\(cal.component(.month, from: selectedDate))月")
                            .font(.system(size: 17, weight: .bold)).foregroundColor(p.textPrimary)
                        Image(systemName: "chevron.down").font(.system(size: 11)).foregroundColor(p.textMuted)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(p.surface.opacity(0.92)).clipShape(Capsule())
                }
                Spacer()
                Button("今天") {
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    selectedDate = Date()
                }
                .font(.system(size: 13, weight: .semibold)).foregroundColor(p.textPrimary)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(p.surface.opacity(0.92)).clipShape(Capsule())
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)

            // Week Calendar Strip
            HStack(spacing: 2) {
                Button {
                    selectedDate = cal.date(byAdding: .weekOfYear, value: -1, to: selectedDate) ?? selectedDate
                } label: { Image(systemName: "chevron.left").font(.system(size: 13)).foregroundColor(p.textMuted).padding(6) }

                ForEach(Array(weekDates.enumerated()), id: \.offset) { idx, d in
                    let ymd = LuminaFormat.ymd(from: d)
                    let isSel = ymd == selYmd
                    let isToday = ymd == todayYmd
                    let colors = Array(Set((byDate[ymd] ?? []).map { $0.colorHex })).prefix(3)
                    Button { selectedDate = d } label: {
                        VStack(spacing: 5) {
                            Text(weekHeaders[idx]).font(.system(size: 11)).foregroundColor(p.textMuted)
                            Text("\(cal.component(.day, from: d))")
                                .font(.system(size: 14, weight: isSel || isToday ? .bold : .medium).monospacedDigit())
                                .foregroundColor(isSel ? .white : p.textPrimary)
                                .frame(width: 32, height: 32)
                                .background(isSel ? p.textPrimary : .clear)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(isToday && !isSel ? p.textPrimary : .clear, lineWidth: 1.2))
                            HStack(spacing: 2) {
                                ForEach(Array(colors), id: \.self) { hex in
                                    Capsule().fill(Color(hex: hex)).frame(width: 6, height: 3)
                                }
                            }.frame(height: 4)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    selectedDate = cal.date(byAdding: .weekOfYear, value: 1, to: selectedDate) ?? selectedDate
                } label: { Image(systemName: "chevron.right").font(.system(size: 13)).foregroundColor(p.textMuted).padding(6) }
            }
            .padding(.horizontal, 8)

            // White Timeline Sheet
            VStack(spacing: 0) {
                ZStack {
                    Capsule().fill(p.cardBorder).frame(width: 34, height: 4)
                    HStack {
                        Spacer()
                        Button("补录") {
                            isBackfillMode = true; eventEditorBox = EditorBox(item: nil)
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(hex: "#D8687B"))
                        .padding(.horizontal, 12).padding(.vertical, 4)
                        .background(Color(hex: "#FFEEF1")).clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)

                if let activeTitle = timerTitle {
                    SwiftUI.TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        let sec = max(1, Int64(ctx.date.timeIntervalSince(timerStartDate)))
                        HStack {
                            Image(systemName: "timer").foregroundColor(p.primary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("正在记录 · \(activeTitle)").font(.system(size: 13.5, weight: .bold))
                                Text(String(format: "%02d:%02d:%02d", sec / 3600, (sec % 3600) / 60, sec % 60))
                                    .font(.system(size: 13, weight: .bold).monospacedDigit()).foregroundColor(p.primary)
                            }
                            Spacer()
                            Button("取消") { timerTitle = nil }.font(.system(size: 12)).foregroundColor(p.textMuted)
                            Button("完成") {
                                store.saveTimelineEvent(
                                    TimelineEvent(
                                        id: "", userId: store.currentUser?.id ?? "", title: activeTitle,
                                        eventDate: LuminaFormat.todayYmd(), startTime: timerStartHm, endTime: LuminaFormat.currentHm(),
                                        durationSeconds: sec, category: timerCategory, iconKey: timerIconKey,
                                        colorHex: timerColorHex, repeatRule: "", note: "",
                                        createdAt: Date.nowMs, updatedAt: Date.nowMs, deletedAt: nil
                                    )
                                )
                                HapticManager.confirm(enabled: store.hapticEnabled)
                                timerTitle = nil
                            }
                            .font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                            .padding(.horizontal, 12).padding(.vertical, 6).background(p.primary).clipShape(Capsule())
                        }
                        .padding(12)
                        .background(p.primarySoft)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(.horizontal, 14).padding(.bottom, 8)
                    }
                }

                ScrollView(showsIndicators: false) {
                    if dayEvents.isEmpty {
                        VStack(spacing: 12) {
                            Spacer().frame(height: 24)
                            Text("这一天还没有时间线记录").font(.system(size: 14.5, weight: .semibold)).foregroundColor(p.textSecondary)
                            Text("点击下方快捷打卡或右下角「+」开始记录").font(.system(size: 12)).foregroundColor(p.textMuted)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(timelinePresets.prefix(5)) { pr in
                                        Button {
                                            store.saveTimelineEvent(
                                                TimelineEvent(
                                                    id: "", userId: store.currentUser?.id ?? "", title: pr.title,
                                                    eventDate: selYmd, startTime: LuminaFormat.currentHm(), endTime: nil,
                                                    durationSeconds: 0, category: pr.category, iconKey: pr.id,
                                                    colorHex: pr.colorHex, repeatRule: "", note: "",
                                                    createdAt: Date.nowMs, updatedAt: Date.nowMs, deletedAt: nil
                                                )
                                            )
                                            HapticManager.confirm(enabled: store.hapticEnabled)
                                        } label: {
                                            HStack(spacing: 5) {
                                                Image(systemName: pr.symbol).foregroundColor(Color(hex: pr.colorHex))
                                                Text(pr.title).font(.system(size: 12.5, weight: .medium)).foregroundColor(p.textPrimary)
                                            }
                                            .padding(.horizontal, 12).padding(.vertical, 8)
                                            .background(Color(hex: pr.bgHex)).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        }
                                    }
                                }.padding(.horizontal, 16)
                            }
                        }
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(dayEvents.enumerated()), id: \.element.id) { idx, ev in
                                timelineRow(ev, showConnector: idx < dayEvents.count - 1)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 96)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(p.surface.opacity(0.94))
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(p.cardBorder, lineWidth: 0.8))
            .padding(.horizontal, 12)
        }
    }

    private func timelineRow(_ ev: TimelineEvent, showConnector: Bool) -> some View {
        let p = store.themeStyle.palette
        let preset = timelinePresets.first { $0.id == ev.iconKey }
        let accent = Color(hex: ev.colorHex)
        return SwipeActionCard(
            actions: [
                SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primary, fgColor: .white) {
                    isBackfillMode = false
                    eventEditorBox = EditorBox(item: ev)
                },
                SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expense, fgColor: .white) {
                    pendingDeleteEvent = ev
                }
            ],
            onTap: { viewingEvent = ev }
        ) {
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 3) {
                    Text(ev.startTime).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundColor(p.textSecondary)
                    if let end = ev.endTime, !end.isEmpty {
                        Text(end).font(.system(size: 11.5).monospacedDigit()).foregroundColor(p.textMuted)
                    }
                    if showConnector {
                        Rectangle().fill(p.cardBorder).frame(width: 1.2, height: 34).padding(.top, 4)
                    }
                }
                .frame(width: 48)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(hex: preset?.bgHex ?? "#EEEEFE"))
                            Image(systemName: preset?.symbol ?? "clock")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(accent)
                        }.frame(width: 38, height: 38)
                        Text(ev.title).font(.system(size: 15.5, weight: .bold)).foregroundColor(p.textPrimary)
                    }
                    if !ev.repeatRule.isEmpty {
                        Text("↻ \(ev.repeatRule)").font(.system(size: 12)).foregroundColor(p.textMuted).padding(.leading, 4)
                    }
                    if let dur = ev.formattedDuration {
                        Text(dur).font(.system(size: 12).monospacedDigit()).foregroundColor(p.textMuted).padding(.leading, 4)
                    }
                    HStack(spacing: 5) {
                        Circle().fill(accent).frame(width: 6, height: 6)
                        Text(ev.category).font(.system(size: 12)).foregroundColor(p.textSecondary)
                        if !ev.note.isEmpty {
                            Text("· \(ev.note)").font(.system(size: 12)).foregroundColor(p.textMuted).lineLimit(1)
                        }
                    }.padding(.leading, 4)
                }
                Spacer()
            }
            .padding(.vertical, 8)
            .background(p.surface.opacity(0.95))
            .contentShape(Rectangle())
        }
    }

    // MARK: - View 1: Todo Tasks

    private var todoTasksBody: some View {
        let p = store.themeStyle.palette
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let wd = cal.component(.weekday, from: today)
        let offsetToMon = wd == 1 ? -6 : (2 - wd)
        let weekMon = cal.date(byAdding: .day, value: offsetToMon, to: today) ?? today
        let weekSun = cal.date(byAdding: .day, value: 6, to: weekMon) ?? today
        let nextWeekSun = cal.date(byAdding: .day, value: 7, to: weekSun) ?? today

        let pending = store.snapshot.todoTasks.filter { !$0.completed }
        let completed = store.snapshot.todoTasks.filter { $0.completed }

        func dueObj(_ t: TodoTask) -> Date? {
            guard let s = t.dueDate, !s.isEmpty else { return nil }
            return cal.startOfDay(for: LuminaFormat.date(fromYmd: s))
        }

        let todayList = pending.filter { dueObj($0) == today }
        let thisWeekList = pending.filter { if let d = dueObj($0) { return d > today && d <= weekSun } else { return false } }
        let nextWeekList = pending.filter { if let d = dueObj($0) { return d > weekSun && d <= nextWeekSun } else { return false } }
        let overdueList = pending.filter { if let d = dueObj($0) { return d < today } else { return false } }
        let laterList = pending.filter { if let d = dueObj($0) { return d > nextWeekSun } else { return true } }
        let maxOverdue = overdueList.compactMap { $0.daysUntilDue }.map { -$0 }.max() ?? 0

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("任务").font(.system(size: 25, weight: .bold)).foregroundColor(p.textPrimary)
                    Text(String(format: "本周从 %02d-%02d 开始，共 %d 件未完成", cal.component(.month, from: weekMon), cal.component(.day, from: weekMon), pending.count))
                        .font(.system(size: 12.5).monospacedDigit()).foregroundColor(p.textMuted)
                }
                .padding(.top, 4)

                todoSection("今天 · \(todayList.count)", items: todayList, emptyText: "今天暂无待办")
                todoSection("本周 · \(thisWeekList.count)", items: thisWeekList, emptyText: "本周其余时间很轻松")
                todoSection("下周 · \(nextWeekList.count)", items: nextWeekList, emptyText: "下周还空着")

                if !overdueList.isEmpty {
                    HStack {
                        Text("往期未完成 · \(overdueList.count)").font(.system(size: 13.5, weight: .semibold)).foregroundColor(p.textSecondary)
                        Spacer()
                        Button("最久 \(maxOverdue) 天 · 顺延今天") {
                            let td = LuminaFormat.todayYmd()
                            for var t in overdueList { t.dueDate = td; store.saveTodoTask(t) }
                            HapticManager.confirm(enabled: store.hapticEnabled)
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(p.primary)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(p.primarySoft).clipShape(Capsule())
                    }
                    ForEach(overdueList) { task in todoCard(task) }
                }

                if !laterList.isEmpty {
                    todoSection("更晚 / 随时 · \(laterList.count)", items: laterList, emptyText: "")
                }

                if !completed.isEmpty {
                    Button { withAnimation { showCompletedTodos.toggle() } } label: {
                        HStack {
                            Text("已完成 · \(completed.count)").font(.system(size: 13.5, weight: .semibold)).foregroundColor(p.textSecondary)
                            Spacer()
                            Image(systemName: showCompletedTodos ? "chevron.up" : "chevron.down").foregroundColor(p.textMuted)
                        }
                    }
                    if showCompletedTodos {
                        ForEach(completed) { task in todoCard(task) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 100)
        }
    }

    @ViewBuilder
    private func todoSection(_ title: String, items: [TodoTask], emptyText: String) -> some View {
        let p = store.themeStyle.palette
        Text(title).font(.system(size: 13.5, weight: .semibold).monospacedDigit()).foregroundColor(p.textSecondary)
        if items.isEmpty && !emptyText.isEmpty {
            Text(emptyText)
                .font(.system(size: 13)).foregroundColor(p.textMuted)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(p.surface.opacity(0.86))
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        } else {
            ForEach(items) { task in todoCard(task) }
        }
    }

    private func todoCard(_ task: TodoTask) -> some View {
        let p = store.themeStyle.palette
        return SwipeActionCard(
            actions: [
                SwipeRowAction(label: "编辑", symbol: "pencil", bgColor: p.primary, fgColor: .white) {
                    todoEditorBox = EditorBox(item: task)
                },
                SwipeRowAction(label: "删除", symbol: "trash", bgColor: p.expense, fgColor: .white) {
                    pendingDeleteTodo = task
                }
            ],
            onTap: { viewingTodo = task }
        ) {
            LuminaCard(cornerRadius: 18, padding: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Button {
                        HapticManager.keyTap(enabled: store.hapticEnabled)
                        store.toggleTodoCompleted(task)
                    } label: {
                        ZStack {
                            Circle().fill(task.completed ? p.primary : p.primarySoft)
                            if task.completed {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundColor(.white)
                            }
                        }.frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 7) {
                        Text(task.title)
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundColor(task.completed ? p.textMuted : p.textPrimary)
                            .strikethrough(task.completed)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                tagPill(task.category, bg: p.primarySoft, fg: p.primary)
                                if !task.subtasks.isEmpty {
                                    let done = task.subtasks.filter { $0.done }.count
                                    tagPill("子任务 \(done)/\(task.subtasks.count)", bg: p.surfaceElevated, fg: p.textSecondary)
                                }
                                if !task.completed, let d = task.daysUntilDue {
                                    if d < 0 { tagPill("逾期 \(-d) 天", bg: Color(hex: "#B56E6E"), fg: .white) }
                                    else if d == 0 { tagPill("今天到期", bg: Color(hex: "#E7ECF5"), fg: Color(hex: "#53647E")) }
                                    else { tagPill("还有 \(d) 天", bg: Color(hex: "#E7ECF5"), fg: Color(hex: "#53647E")) }
                                }
                                if !task.repeatLabel.isEmpty {
                                    tagPill(task.repeatLabel, bg: Color(hex: "#ECE6F8"), fg: Color(hex: "#6B5A96"))
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func tagPill(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundColor(fg)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(bg).clipShape(Capsule())
    }

    private func eventDetailSheet(_ ev: TimelineEvent) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                List {
                    HStack { Text("日期"); Spacer(); Text(ev.eventDate).monospacedDigit() }
                    HStack { Text("时间"); Spacer(); Text(ev.endTime != nil ? "\(ev.startTime) - \(ev.endTime!)" : ev.startTime).monospacedDigit() }
                    if let dur = ev.formattedDuration { HStack { Text("记录时长"); Spacer(); Text(dur.replacingOccurrences(of: "时长 ", with: "")).monospacedDigit() } }
                    HStack { Text("分类"); Spacer(); Text(ev.category) }
                    if !ev.repeatRule.isEmpty { HStack { Text("重复"); Spacer(); Text(ev.repeatRule) } }
                    if !ev.note.isEmpty { HStack { Text("备注"); Spacer(); Text(ev.note) } }
                }
                DetailActionFooter(
                    deleteTitle: "确认删除这条时间线？",
                    deleteMessage: "删除后无法恢复，确定要继续吗？",
                    onDelete: {
                        viewingEvent = nil
                        store.deleteTimelineEvent(ev.id)
                    },
                    onEdit: {
                        viewingEvent = nil
                        isBackfillMode = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                            eventEditorBox = EditorBox(item: ev)
                        }
                    }
                )
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
            }
            .navigationTitle(ev.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
    }
}

private struct TimelineEventEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: TimelineEvent?
    let defaultDate: Date
    let isBackfill: Bool
    let canStartTimer: Bool
    let onStartTimer: (String, String, String, String) -> Void

    @State private var title: String
    @State private var date: Date
    @State private var startTime: String
    @State private var endTime: String
    @State private var category: String
    @State private var iconKey: String
    @State private var colorHex: String
    @State private var repeatRule: String
    @State private var note: String

    init(
        editing: TimelineEvent?,
        defaultDate: Date,
        isBackfill: Bool,
        canStartTimer: Bool,
        onStartTimer: @escaping (String, String, String, String) -> Void
    ) {
        self.editing = editing
        self.defaultDate = defaultDate
        self.isBackfill = isBackfill
        self.canStartTimer = canStartTimer
        self.onStartTimer = onStartTimer
        if let e = editing {
            _title = State(initialValue: e.title)
            _date = State(initialValue: LuminaFormat.date(fromYmd: e.eventDate))
            _startTime = State(initialValue: e.startTime)
            _endTime = State(initialValue: e.endTime ?? "")
            _category = State(initialValue: e.category)
            _iconKey = State(initialValue: e.iconKey)
            _colorHex = State(initialValue: e.colorHex)
            _repeatRule = State(initialValue: e.repeatRule)
            _note = State(initialValue: e.note)
        } else {
            _title = State(initialValue: "")
            _date = State(initialValue: defaultDate)
            _startTime = State(initialValue: LuminaFormat.currentHm())
            _endTime = State(initialValue: "")
            _category = State(initialValue: "个人")
            _iconKey = State(initialValue: "coding")
            _colorHex = State(initialValue: "#7B7AF7")
            _repeatRule = State(initialValue: "")
            _note = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("快捷模板") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(timelinePresets) { pr in
                                Button {
                                    iconKey = pr.id; category = pr.category; colorHex = pr.colorHex
                                    if title.isEmpty { title = pr.title }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: pr.symbol).foregroundColor(Color(hex: pr.colorHex))
                                        Text(pr.title).font(.system(size: 12))
                                    }
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Color(hex: pr.bgHex)).clipShape(Capsule())
                                }
                            }
                        }
                    }
                }
                Section("记录详情") {
                    TextField("活动名称（如 Coding / Fitness / 喝水）", text: $title)
                    DatePicker("日期", selection: $date, displayedComponents: .date)
                    TextField("开始时间（HH:mm）", text: $startTime)
                    TextField("结束时间（选填，HH:mm）", text: $endTime)
                    Picker("分类", selection: $category) {
                        ForEach(["工作", "个人", "健康", "学习", "生活", "娱乐"], id: \.self) { Text($0).tag($0) }
                    }
                    TextField("重复规则（选填）", text: $repeatRule)
                    TextField("备注（选填）", text: $note)
                }
                if canStartTimer && !isBackfill {
                    Section {
                        Button("立即开始实时计时") {
                            onStartTimer(title.isEmpty ? "专注计时" : title, category, iconKey, colorHex)
                        }
                    }
                }
            }
            .navigationTitle(editing != nil ? "编辑时间线" : (isBackfill ? "补录时间线" : "记录时间线"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        let row = TimelineEvent(
                            id: editing?.id ?? "",
                            userId: store.currentUser?.id ?? "",
                            title: title,
                            eventDate: LuminaFormat.ymd(from: date),
                            startTime: startTime.isEmpty ? LuminaFormat.currentHm() : startTime,
                            endTime: endTime.nilIfBlank,
                            durationSeconds: editing?.durationSeconds ?? 0,
                            category: category,
                            iconKey: iconKey,
                            colorHex: colorHex,
                            repeatRule: repeatRule,
                            note: note,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveTimelineEvent(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
        }
    }
}

private struct TodoDetailSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let task: TodoTask
    let onEdit: () -> Void
    @State private var newSubTitle = ""

    private var latest: TodoTask {
        store.snapshot.todoTasks.first(where: { $0.id == task.id }) ?? task
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                List {
                    Section {
                        HStack { Text("分类"); Spacer(); Text(latest.category) }
                        HStack { Text("截止日期"); Spacer(); Text(latest.dueDate ?? "未设置").monospacedDigit() }
                        if !latest.repeatLabel.isEmpty { HStack { Text("周期/提醒"); Spacer(); Text(latest.repeatLabel) } }
                        if !latest.note.isEmpty { HStack { Text("备注"); Spacer(); Text(latest.note) } }
                    }
                    Section("子任务 (\(latest.subtasks.filter { $0.done }.count)/\(latest.subtasks.count))") {
                        ForEach(Array(latest.subtasks.enumerated()), id: \.offset) { idx, sub in
                            Button {
                                var list = latest.subtasks
                                list[idx].done.toggle()
                                var upd = latest
                                upd.subtasksJson = TodoTask.encodeSubtasks(list)
                                store.saveTodoTask(upd)
                            } label: {
                                HStack {
                                    Image(systemName: sub.done ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(sub.done ? store.themeStyle.palette.primary : .secondary)
                                    Text(sub.title).strikethrough(sub.done).foregroundColor(sub.done ? .secondary : .primary)
                                }
                            }
                        }
                        HStack {
                            TextField("添加子任务...", text: $newSubTitle)
                            Button("添加") {
                                let clean = newSubTitle.trimmingCharacters(in: .whitespaces)
                                guard !clean.isEmpty else { return }
                                var upd = latest
                                upd.subtasksJson = TodoTask.encodeSubtasks(latest.subtasks + [TodoSubtask(title: clean, done: false)])
                                store.saveTodoTask(upd)
                                newSubTitle = ""
                            }
                        }
                    }
                }
                DetailActionFooter(
                    deleteTitle: "确认删除这条待办任务？",
                    deleteMessage: "删除后该任务及子任务将被移除。",
                    onDelete: {
                        store.deleteTodoTask(latest.id)
                        dismiss()
                    },
                    onEdit: onEdit
                )
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
            }
            .navigationTitle(latest.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}

private struct TodoTaskEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let editing: TodoTask?

    @State private var title: String
    @State private var category: String
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var repeatLabel: String
    @State private var subtasksText: String
    @State private var note: String

    init(editing: TodoTask?) {
        self.editing = editing
        if let e = editing {
            _title = State(initialValue: e.title)
            _category = State(initialValue: e.category)
            let hasD = !(e.dueDate ?? "").isEmpty
            _hasDueDate = State(initialValue: hasD)
            _dueDate = State(initialValue: hasD ? LuminaFormat.date(fromYmd: e.dueDate ?? LuminaFormat.todayYmd()) : Date())
            _repeatLabel = State(initialValue: e.repeatLabel)
            _subtasksText = State(initialValue: e.subtasks.map { $0.title }.joined(separator: "\n"))
            _note = State(initialValue: e.note)
        } else {
            _title = State(initialValue: "")
            _category = State(initialValue: "其他")
            _hasDueDate = State(initialValue: true)
            _dueDate = State(initialValue: Date())
            _repeatLabel = State(initialValue: "")
            _subtasksText = State(initialValue: "")
            _note = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("任务标题（如 整理12月方案）", text: $title)
                Picker("分类", selection: $category) {
                    ForEach(["其他", "工作", "个人", "学习", "生活"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented)
                Toggle("设定截止日期", isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("截止日期", selection: $dueDate, displayedComponents: .date)
                }
                TextField("重复/提醒标签（如 每天 10:00）", text: $repeatLabel)
                Section("子任务（每行一条，选填）") {
                    TextEditor(text: $subtasksText).frame(minHeight: 80)
                }
                TextField("备注（选填）", text: $note)
            }
            .navigationTitle(editing != nil ? "编辑待办任务" : "新建待办任务")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        let oldDone = Dictionary(uniqueKeysWithValues: (editing?.subtasks ?? []).map { ($0.title, $0.done) })
                        let subs = subtasksText.components(separatedBy: "\n")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                            .map { TodoSubtask(title: $0, done: oldDone[$0] ?? false) }
                        let row = TodoTask(
                            id: editing?.id ?? "",
                            userId: store.currentUser?.id ?? "",
                            title: title,
                            category: category,
                            dueDate: hasDueDate ? LuminaFormat.ymd(from: dueDate) : nil,
                            dueTime: nil,
                            repeatLabel: repeatLabel,
                            subtasksJson: TodoTask.encodeSubtasks(subs),
                            isCompleted: editing?.isCompleted ?? 0,
                            completedAt: editing?.completedAt,
                            colorHex: editing?.colorHex ?? "#7B7AF7",
                            note: note,
                            createdAt: editing?.createdAt ?? Date.nowMs,
                            updatedAt: Date.nowMs,
                            deletedAt: nil
                        )
                        store.saveTodoTask(row)
                        dismiss()
                    }.fontWeight(.bold)
                }
            }
        }
    }
}
