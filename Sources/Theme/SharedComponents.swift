import SwiftUI
import UIKit

// MARK: - Identifiable Editor Box (Prevents SwiftUI .sheet(isPresented:) stale-nil edit bug)

struct EditorBox<Item>: Identifiable {
    let id = UUID()
    let item: Item?
}

// MARK: - Persistent Local Image Cache (Disk + RAM) for Avatars, Assets & Custom Backgrounds

final class LocalImageCache {
    static let shared = LocalImageCache()

    private let memCache = NSCache<NSString, UIImage>()
    private let diskDir: URL

    private init() {
        memCache.countLimit = 120
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        diskDir = base.appendingPathComponent("HeynoteImageCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: diskDir, withIntermediateDirectories: true)
    }

    private func stableHash(_ key: String) -> String {
        var h: UInt64 = 14695981039346656037
        for b in key.utf8 {
            h ^= UInt64(b)
            h = h &* 1099511628211
        }
        return String(format: "%016llx", h)
    }

    private func fileURL(forKey key: String) -> URL {
        diskDir.appendingPathComponent(stableHash(key) + ".img")
    }

    func localFileImage(path: String) -> UIImage? {
        let k = ("file:" + path) as NSString
        if let hit = memCache.object(forKey: k) { return hit }
        guard let img = UIImage(contentsOfFile: path) else { return nil }
        memCache.setObject(img, forKey: k)
        return img
    }

    func cachedRemoteImage(forKey key: String) -> UIImage? {
        let k = key as NSString
        if let hit = memCache.object(forKey: k) { return hit }
        let url = fileURL(forKey: key)
        guard let data = try? Data(contentsOf: url), let img = UIImage(data: data) else { return nil }
        memCache.setObject(img, forKey: k)
        return img
    }

    @discardableResult
    func store(data: Data, forKey key: String) -> UIImage? {
        let url = fileURL(forKey: key)
        try? data.write(to: url, options: .atomic)
        guard let img = UIImage(data: data) else { return nil }
        memCache.setObject(img, forKey: key as NSString)
        return img
    }

    func loadRemoteImage(urlString: String) async -> UIImage? {
        if let existing = cachedRemoteImage(forKey: urlString) {
            return existing
        }
        guard let url = URL(string: urlString) else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            return store(data: data, forKey: urlString)
        } catch {
            return nil
        }
    }
}

struct CachedRemoteImage<Placeholder: View>: View {
    let urlString: String?
    let placeholder: () -> Placeholder

    @State private var loadedImage: UIImage? = nil

    init(urlString: String?, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.urlString = urlString
        self.placeholder = placeholder
        if let s = urlString, !s.isEmpty {
            _loadedImage = State(initialValue: LocalImageCache.shared.cachedRemoteImage(forKey: s))
        }
    }

    var body: some View {
        Group {
            if let ui = loadedImage ?? (urlString.flatMap { LocalImageCache.shared.cachedRemoteImage(forKey: $0) }) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder()
            }
        }
        .task(id: urlString ?? "") {
            guard let s = urlString, s.hasPrefix("http") else { return }
            if let cached = LocalImageCache.shared.cachedRemoteImage(forKey: s) {
                loadedImage = cached
                return
            }
            if let img = await LocalImageCache.shared.loadRemoteImage(urlString: s) {
                loadedImage = img
            }
        }
    }
}

// MARK: - Unified Bottom-Right Detail Action Footer (Matches Memo Detail Style + Confirm Delete)

struct DetailActionFooter: View {
    @EnvironmentObject var store: AppStore
    var deleteTitle: String = "确认删除这条记录？"
    var deleteMessage: String = "删除后30天内可在「我的 → 最近删除」中恢复。"
    var reimburseLabel: String? = nil
    var onReimburse: ((Bool) -> Void)? = nil
    var extraLabel: String? = nil
    var extraTint: Color = Color(hex: "#16A37A")
    var onExtra: (() -> Void)? = nil
    let onDelete: () -> Void
    let onEdit: () -> Void

    @State private var showDeleteConfirm = false
    @State private var showReimburseDialog = false

    var body: some View {
        let p = store.themeStyle.palette
        HStack(spacing: 12) {
            Spacer()
            if let xLabel = extraLabel, let xAction = onExtra {
                Button {
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    xAction()
                } label: {
                    Text(xLabel)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(extraTint)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(extraTint.opacity(0.12))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            if let rLabel = reimburseLabel, onReimburse != nil {
                Button {
                    HapticManager.keyTap(enabled: store.hapticEnabled)
                    showReimburseDialog = true
                } label: {
                    Text(rLabel)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(Color(hex: "#16A37A"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color(hex: "#E4F6EE"))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Button {
                HapticManager.keyTap(enabled: store.hapticEnabled)
                showDeleteConfirm = true
            } label: {
                Text("删除")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(p.expense)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
            }
            .buttonStyle(.plain)

            Button {
                HapticManager.keyTap(enabled: store.hapticEnabled)
                onEdit()
            } label: {
                Text("编辑")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(p.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(p.primarySoft)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 6)
        .alert(deleteTitle, isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) {}
            Button("确认删除", role: .destructive) { onDelete() }
        } message: {
            Text(deleteMessage)
        }
        .confirmationDialog("确认已完成报销？", isPresented: $showReimburseDialog, titleVisibility: .visible) {
            Button("仅改状态，不改账单统计") { onReimburse?(false) }
            Button("标记已报销并设为「不入账」") { onReimburse?(true) }
            Button("取消", role: .cancel) {}
        } message: {
            Text("对应备忘录也会自动归入「已报销」分类。「不入账」将不计入收支统计并回滚账户余额。")
        }
    }
}

// MARK: - Activity Share Sheet (Export .txt Report)

struct ShareSheetView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Savings Milestone Confetti Overlay (50% / 100%)

private struct ConfettiParticle: Identifiable {
    let id: Int
    let startXFrac: Double
    let vx: Double
    let vy: Double
    let gravity: Double
    let sizeW: Double
    let sizeH: Double
    let rotSpeed: Double
    let initRot: Double
    let color: Color
    let isCircle: Bool
}

struct SavingsMilestoneConfettiOverlay: View {
    let event: SavingsMilestoneEvent
    let hapticEnabled: Bool
    let palette: LuminaPalette
    let onDismiss: () -> Void

    @State private var startDate: Date = Date()
    @State private var particles: [ConfettiParticle] = []

    private let duration: Double = 2.6

    var body: some View {
        SwiftUI.TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            overlayBody(elapsed: timeline.date.timeIntervalSince(startDate))
        }
        .onAppear {
            startDate = Date()
            particles = Self.makeParticles()
            HapticManager.confirm(enabled: hapticEnabled)
            DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.15) {
                onDismiss()
            }
        }
        .onTapGesture { onDismiss() }
    }

    private func overlayBody(elapsed: Double) -> some View {
        let t = min(max(elapsed / duration, 0.0), 1.0)
        let cardAlpha: Double = t < 0.12 ? (t / 0.12) : (t > 0.84 ? (1.0 - t) / 0.16 : 1.0)
        let isComplete = event.milestonePercent >= 100
        let accent = isComplete ? Color(hex: "#2FA37E") : palette.primary

        return ZStack {
            Canvas { ctx, size in
                drawConfetti(ctx: &ctx, size: size, t: t)
            }
            .allowsHitTesting(false)

            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.14))
                        .frame(width: 48, height: 48)
                    Image(systemName: isComplete ? "trophy.fill" : "sparkles")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(accent)
                }
                Text(isComplete ? "目标 100% 达成！" : "里程碑突破 50%！")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(palette.textPrimary)
                Text(isComplete ? "存钱计划「\(event.planName)」圆满完成，为你鼓掌" : "存钱计划「\(event.planName)」已过半程，继续保持节奏")
                    .font(.system(size: 13))
                    .foregroundColor(palette.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .background(palette.surface.opacity(0.97))
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(accent.opacity(0.35), lineWidth: 1.2)
            )
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .shadow(color: accent.opacity(0.24), radius: 18, y: 8)
            .padding(.horizontal, 32)
            .opacity(cardAlpha)
        }
        .ignoresSafeArea()
    }

    private func drawConfetti(ctx: inout GraphicsContext, size: CGSize, t: Double) {
        let fadeAlpha = t > 0.72 ? max(0.0, (1.0 - t) / 0.28) : 1.0
        for p in particles {
            let x = size.width * p.startXFrac + p.vx * size.width * t
            let y = size.height * 0.34 + p.vy * size.height * t + 0.5 * p.gravity * size.height * t * t
            if y > size.height + 30 { continue }
            var copy = ctx
            copy.translateBy(x: x, y: y)
            copy.rotate(by: .degrees(p.initRot + p.rotSpeed * t))
            let rect = CGRect(x: -p.sizeW / 2, y: -p.sizeH / 2, width: p.sizeW, height: p.sizeH)
            let path = p.isCircle ? Path(ellipseIn: rect) : Path(rect)
            copy.fill(path, with: .color(p.color.opacity(0.9 * fadeAlpha)))
        }
    }

    private static func makeParticles() -> [ConfettiParticle] {
        let colors: [Color] = [
            Color(hex: "#7B7AF7"),
            Color(hex: "#2FA37E"),
            Color(hex: "#F5A65B"),
            Color(hex: "#EC6C99"),
            Color(hex: "#5A8BE8"),
            Color(hex: "#F2C94C")
        ]
        return (0..<48).map { i in
            let angle = Double.random(in: 210...330) * Double.pi / 180.0
            let speed = Double.random(in: 0.26...0.74)
            return ConfettiParticle(
                id: i,
                startXFrac: Double.random(in: 0.14...0.86),
                vx: cos(angle) * speed * 0.52,
                vy: sin(angle) * speed,
                gravity: Double.random(in: 0.92...1.72),
                sizeW: Double.random(in: 5...10),
                sizeH: Double.random(in: 6...13),
                rotSpeed: Double.random(in: -240...240),
                initRot: Double.random(in: 0...360),
                color: colors[i % colors.count],
                isCircle: i % 4 == 0
            )
        }
    }
}

// MARK: - Lightweight Reusable Left-Swipe Action Container (Works Inside ScrollView)

struct SwipeRowAction: Identifiable {
    let id = UUID()
    let label: String
    let symbol: String
    let bgColor: Color
    let fgColor: Color
    let action: () -> Void
}

struct SwipeActionCard<Content: View>: View {
    let actions: [SwipeRowAction]
    let onTap: () -> Void
    let content: () -> Content

    private enum DragLock {
        case undecided
        case horizontal
        case vertical
    }

    @State private var offsetX: CGFloat = 0
    @State private var dragStartX: CGFloat = 0
    @State private var dragLock: DragLock = .undecided
    @GestureState private var isDragging: Bool = false

    private var revealWidth: CGFloat {
        CGFloat(actions.count) * 66.0 + 6.0
    }

    init(
        actions: [SwipeRowAction],
        onTap: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.actions = actions
        self.onTap = onTap
        self.content = content
    }

    var body: some View {
        let revealed = max(0, -offsetX)
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .offset(x: offsetX)
            .contentShape(Rectangle())
            .onTapGesture {
                if offsetX < -10 {
                    closeActions()
                } else {
                    onTap()
                }
            }
            .overlay(alignment: .trailing) {
                if !actions.isEmpty && revealed > 0.5 {
                    actionStrip
                        .frame(width: revealWidth, alignment: .trailing)
                        .frame(width: revealed, alignment: .trailing)
                        .clipped()
                        .opacity(min(1.0, Double(revealed / 24.0)))
                        .allowsHitTesting(offsetX < -20)
                }
            }
            .clipped()
            .simultaneousGesture(swipeGesture)
            .onChange(of: isDragging) { active in
                if !active {
                    DispatchQueue.main.async {
                        dragLock = .undecided
                        if offsetX != dragStartX {
                            let snapped: CGFloat = offsetX < -revealWidth * 0.38 ? -revealWidth : 0
                            dragStartX = snapped
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                                offsetX = snapped
                            }
                        }
                    }
                }
            }
    }

    private func closeActions() {
        dragStartX = 0
        dragLock = .undecided
        withAnimation(.easeOut(duration: 0.2)) {
            offsetX = 0
        }
    }

    private var actionStrip: some View {
        HStack(spacing: 6) {
            ForEach(actions) { item in
                Button {
                    closeActions()
                    item.action()
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 14, weight: .semibold))
                        Text(item.label)
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(item.fgColor)
                    .frame(width: 60)
                    .frame(maxHeight: .infinity)
                    .background(item.bgColor)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 2)
        .padding(.trailing, 2)
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($isDragging) { _, state, _ in
                state = true
            }
            .onChanged { value in
                guard !actions.isEmpty else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if dragLock == .undecided {
                    if abs(dx) >= 8 || abs(dy) >= 8 {
                        dragLock = abs(dx) > abs(dy) * 1.15 ? .horizontal : .vertical
                    }
                }
                guard dragLock == .horizontal else { return }
                let next = dragStartX + dx
                offsetX = min(0, max(-revealWidth, next))
            }
            .onEnded { value in
                guard !actions.isEmpty else { return }
                let wasHorizontal = dragLock == .horizontal
                dragLock = .undecided
                guard wasHorizontal else {
                    withAnimation(.easeOut(duration: 0.2)) { offsetX = dragStartX }
                    return
                }
                let dx = value.translation.width
                let predictedDx = value.predictedEndTranslation.width
                let shouldOpen: Bool
                if dx < -16 && predictedDx < -60 {
                    shouldOpen = true
                } else if dx > 16 && predictedDx > 40 {
                    shouldOpen = false
                } else {
                    shouldOpen = offsetX < -revealWidth * 0.38
                }
                let snapped: CGFloat = shouldOpen ? -revealWidth : 0
                dragStartX = snapped
                withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                    offsetX = snapped
                }
            }
    }
}

// MARK: - Global Theme Backdrop (Uses LocalImageCache so scrolling never re-decodes background JPEG)

struct LuminaBackdrop<Content: View>: View {
    @EnvironmentObject var store: AppStore
    let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        let p = store.themeStyle.palette
        ZStack {
            if let path = store.customBgPath, let uiImg = LocalImageCache.shared.localFileImage(path: path) {
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
                p.background.opacity(store.customBgVeilAlpha)
                    .ignoresSafeArea()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [p.background, Color.white.opacity(0.65), p.background],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    RadialGradient(
                        colors: [p.topGlow.opacity(0.55), p.midGlow.opacity(0.20), .clear],
                        center: UnitPoint(x: 0.90, y: 0.05),
                        startRadius: 10,
                        endRadius: 320
                    )
                    RadialGradient(
                        colors: [p.midGlow.opacity(0.30), .clear],
                        center: UnitPoint(x: 0.12, y: 0.42),
                        startRadius: 10,
                        endRadius: 240
                    )
                }
                .ignoresSafeArea()
            }

            content()
        }
    }
}

// MARK: - Reusable Soft White Card (Adapts to Frosted Glass over Custom Background)

struct LuminaCard<Content: View>: View {
    @EnvironmentObject var store: AppStore
    var cornerRadius: CGFloat = 22
    var padding: CGFloat = 16
    let content: () -> Content

    init(cornerRadius: CGFloat = 22, padding: CGFloat = 16, @ViewBuilder content: @escaping () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content
    }

    var body: some View {
        let p = store.themeStyle.palette
        let hasBg = store.customBgPath != nil
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hasBg ? Color.white.opacity(0.88) : p.surface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(p.cardBorder, lineWidth: 0.9)
            )
            .shadow(color: p.cardShadow.opacity(0.08), radius: 12, x: 0, y: 6)
    }
}

// MARK: - Soft Circle Category Icon Badge

struct CategoryIconBadge: View {
    let iconKey: String
    let color: Color
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.14))
            Image(systemName: CategoryIconLibrary.symbol(for: iconKey))
                .font(.system(size: size * 0.44, weight: .medium))
                .foregroundColor(color)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Frosted Gradient Donut Chart

struct DonutSegment: Identifiable {
    let id = UUID()
    let name: String
    let value: Double
    let color: Color
}

struct LuminousDonutChart: View {
    let segments: [DonutSegment]
    let centerLabel: String
    let centerValue: String
    var size: CGFloat = 124
    var lineWidth: CGFloat = 18
    var primaryColor: Color

    var body: some View {
        let total = max(segments.reduce(0.0) { $0 + $1.value }, 0.0001)
        ZStack {
            Canvas { ctx, canvasSize in
                let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                let radius = min(canvasSize.width, canvasSize.height) / 2 - lineWidth / 2 - 2

                var track = Path()
                track.addArc(center: center, radius: radius, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false)
                ctx.stroke(track, with: .color(primaryColor.opacity(0.10)), lineWidth: lineWidth)

                if segments.isEmpty || segments.reduce(0.0, { $0 + $1.value }) <= 0 {
                    return
                }

                let gapDeg = segments.count > 1 ? 3.5 : 0.0
                var startDeg = -90.0
                for seg in segments {
                    let sweep = (seg.value / total) * 360.0
                    let drawSweep = max(1.0, sweep - gapDeg)
                    var arc = Path()
                    arc.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(startDeg + gapDeg / 2),
                        endAngle: .degrees(startDeg + gapDeg / 2 + drawSweep),
                        clockwise: false
                    )
                    ctx.stroke(
                        arc,
                        with: .linearGradient(
                            Gradient(colors: [seg.color.opacity(0.78), seg.color]),
                            startPoint: CGPoint(x: 0, y: 0),
                            endPoint: CGPoint(x: canvasSize.width, y: canvasSize.height)
                        ),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    startDeg += sweep
                }
            }

            VStack(spacing: 2) {
                Text(centerLabel)
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                Text(centerValue)
                    .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: size - lineWidth * 2 - 8)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Smooth Beautified Area Trend Chart (Home Page)

struct TrendDataPoint {
    let xFraction: Double // 0..1
    let value: Double
    var label: String = ""
}

struct LavenderAreaTrendChart: View {
    let points: [TrendDataPoint]
    let accent: Color
    var hideAmounts: Bool = false

    private var peakPoint: TrendDataPoint? {
        points.filter { $0.value > 0 }.max(by: { $0.value < $1.value })
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Canvas { ctx, size in
                drawTrend(ctx: &ctx, size: size)
            }

            if let peak = peakPoint {
                let textVal = hideAmounts ? "****" : String(format: "¥%.2f", peak.value)
                let prefix = peak.label.isEmpty ? "峰值" : peak.label
                Text("\(prefix) \(textVal)")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accent.opacity(0.11))
                    .clipShape(Capsule())
                    .padding(.top, 2)
                    .padding(.trailing, 4)
            } else {
                Text("暂无走势数据")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary.opacity(0.75))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func drawTrend(ctx: inout GraphicsContext, size: CGSize) {
        let padTop: CGFloat = 22
        let padBot: CGFloat = 10
        let padX: CGFloat = 8
        let w = max(1, size.width - padX * 2)
        let h = max(1, size.height - padTop - padBot)

        for i in 0...2 {
            let y = padTop + h * CGFloat(i) / 2.0
            var g = Path()
            g.move(to: CGPoint(x: padX, y: y))
            g.addLine(to: CGPoint(x: size.width - padX, y: y))
            ctx.stroke(g, with: .color(Color.gray.opacity(0.13)), style: StrokeStyle(lineWidth: 0.8, dash: [4, 4]))
        }

        let maxVal = points.map { $0.value }.max() ?? 0.0
        guard maxVal > 0, points.count >= 2 else { return }

        let cgPts: [CGPoint] = points.map { pt in
            let norm = max(0.0, min(1.0, pt.value / maxVal))
            return CGPoint(
                x: padX + w * CGFloat(pt.xFraction),
                y: padTop + h * (1.0 - CGFloat(norm))
            )
        }

        var linePath = Path()
        linePath.move(to: cgPts[0])
        for i in 1..<cgPts.count {
            let prev = cgPts[i - 1]
            let curr = cgPts[i]
            let midX = (prev.x + curr.x) / 2.0
            linePath.addCurve(
                to: curr,
                control1: CGPoint(x: midX, y: prev.y),
                control2: CGPoint(x: midX, y: curr.y)
            )
        }

        var areaPath = linePath
        areaPath.addLine(to: CGPoint(x: cgPts.last!.x, y: size.height - padBot))
        areaPath.addLine(to: CGPoint(x: cgPts.first!.x, y: size.height - padBot))
        areaPath.closeSubpath()

        ctx.fill(
            areaPath,
            with: .linearGradient(
                Gradient(colors: [accent.opacity(0.30), accent.opacity(0.09), accent.opacity(0.01)]),
                startPoint: CGPoint(x: 0, y: padTop),
                endPoint: CGPoint(x: 0, y: size.height - padBot)
            )
        )
        ctx.stroke(
            linePath,
            with: .linearGradient(
                Gradient(colors: [accent.opacity(0.75), accent]),
                startPoint: CGPoint(x: padX, y: 0),
                endPoint: CGPoint(x: size.width - padX, y: 0)
            ),
            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
        )

        if let peak = cgPts.min(by: { $0.y < $1.y }) {
            // Soft outer halo + crisp peak dot
            ctx.fill(Path(ellipseIn: CGRect(x: peak.x - 8, y: peak.y - 8, width: 16, height: 16)), with: .color(accent.opacity(0.18)))
            ctx.fill(Path(ellipseIn: CGRect(x: peak.x - 4.5, y: peak.y - 4.5, width: 9, height: 9)), with: .color(.white))
            ctx.stroke(Path(ellipseIn: CGRect(x: peak.x - 4.5, y: peak.y - 4.5, width: 9, height: 9)), with: .color(accent), lineWidth: 2.2)
        }
    }
}

// MARK: - Liquid Wave Budget Gauge (Planning Page Only — Never on Home)

struct LiquidWaveBudgetGauge: View {
    let remainingRatio: Double // 0..1
    let isOverBudget: Bool
    let centerTitle: String
    let centerAmount: String
    let accent: Color
    var size: CGFloat = 152

    var body: some View {
        let clampedRatio: Double = min(max(remainingRatio, 0.0), 1.0)
        let fillColor: Color = isOverBudget ? Color(hex: "#E6687C") : accent

        SwiftUI.TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            gaugeContent(date: timeline.date, ratio: clampedRatio, fillColor: fillColor)
        }
    }

    private func gaugeContent(date: Date, ratio: Double, fillColor: Color) -> some View {
        let phase: Double = date.timeIntervalSinceReferenceDate * 2.1
        return ZStack {
            Canvas { ctx, canvasSize in
                drawGauge(ctx: &ctx, canvasSize: canvasSize, ratio: ratio, phase: phase, fillColor: fillColor)
            }
            centerLabels(ratio: ratio, fillColor: fillColor)
        }
        .frame(width: size, height: size)
    }

    private func centerLabels(ratio: Double, fillColor: Color) -> some View {
        let useWhiteText = ratio > 0.56
        return VStack(spacing: 3) {
            Text(centerTitle)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(useWhiteText ? Color.white.opacity(0.92) : Color.secondary)
            Text(centerAmount)
                .font(.system(size: 19, weight: .bold).monospacedDigit())
                .foregroundColor(useWhiteText ? Color.white : (isOverBudget ? fillColor : Color.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(width: size * 0.72)
    }

    private func drawGauge(
        ctx: inout GraphicsContext,
        canvasSize: CGSize,
        ratio: Double,
        phase: Double,
        fillColor: Color
    ) {
        let w = canvasSize.width
        let h = canvasSize.height
        let center = CGPoint(x: w / 2.0, y: h / 2.0)
        let outerR = min(w, h) / 2.0 - 6.0
        let innerR = outerR - 9.0

        var trackArc = Path()
        trackArc.addArc(center: center, radius: outerR, startAngle: .degrees(145), endAngle: .degrees(395), clockwise: false)
        ctx.stroke(trackArc, with: .color(fillColor.opacity(0.14)), style: StrokeStyle(lineWidth: 8, lineCap: .round))

        let sweep = 250.0 * (isOverBudget ? 1.0 : ratio)
        if sweep > 1.0 {
            var activeArc = Path()
            activeArc.addArc(center: center, radius: outerR, startAngle: .degrees(145), endAngle: .degrees(145 + sweep), clockwise: false)
            ctx.stroke(
                activeArc,
                with: .linearGradient(
                    Gradient(colors: [fillColor.opacity(0.70), fillColor]),
                    startPoint: CGPoint(x: 0, y: h),
                    endPoint: CGPoint(x: w, y: 0)
                ),
                style: StrokeStyle(lineWidth: 8, lineCap: .round)
            )
        }

        let sphereRect = CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2.0, height: innerR * 2.0)
        let sphereClip = Path(ellipseIn: sphereRect)
        ctx.fill(sphereClip, with: .color(fillColor.opacity(0.06)))

        ctx.drawLayer { layer in
            layer.clip(to: sphereClip)
            let levelRatio = isOverBudget ? 0.16 : max(0.08, min(0.94, ratio))
            let baseY = sphereRect.maxY - sphereRect.height * CGFloat(levelRatio)

            let backWave = makeWavePath(in: sphereRect, baseY: baseY - 2.0, amp: 5.0, freq: 1.5, phase: phase + 1.4)
            layer.fill(backWave, with: .color(fillColor.opacity(0.24)))

            let frontWave = makeWavePath(in: sphereRect, baseY: baseY, amp: 6.5, freq: 1.8, phase: phase)
            layer.fill(
                frontWave,
                with: .linearGradient(
                    Gradient(colors: [fillColor.opacity(0.45), fillColor.opacity(0.78)]),
                    startPoint: CGPoint(x: center.x, y: baseY),
                    endPoint: CGPoint(x: center.x, y: sphereRect.maxY)
                )
            )
        }

        ctx.stroke(sphereClip, with: .color(fillColor.opacity(0.20)), lineWidth: 1.2)
    }

    private func makeWavePath(in rect: CGRect, baseY: CGFloat, amp: CGFloat, freq: Double, phase: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        var x = rect.minX
        while x <= rect.maxX + 2.0 {
            let normX = Double((x - rect.minX) / max(1.0, rect.width))
            let waveY = baseY + CGFloat(sin(normX * Double.pi * 2.0 * freq + phase)) * amp
            path.addLine(to: CGPoint(x: x, y: waveY))
            x += 3.0
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
