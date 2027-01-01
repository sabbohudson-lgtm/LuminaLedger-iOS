import SwiftUI
import UIKit

// MARK: - Global Theme Backdrop (with Optional Custom Gallery Image + Frosted Veil)

struct LuminaBackdrop<Content: View>: View {
    @EnvironmentObject var store: AppStore
    let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        let p = store.themeStyle.palette
        ZStack {
            if let path = store.customBgPath, let uiImg = UIImage(contentsOfFile: path) {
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

                // Outer frosted halo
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

// MARK: - Smooth Area Trend Chart (Home Page)

struct TrendDataPoint {
    let xFraction: Double // 0..1
    let value: Double
}

struct LavenderAreaTrendChart: View {
    let points: [TrendDataPoint]
    let accent: Color

    var body: some View {
        Canvas { ctx, size in
            let padTop: CGFloat = 10
            let padBot: CGFloat = 10
            let padX: CGFloat = 6
            let w = size.width - padX * 2
            let h = size.height - padTop - padBot

            // Subtle horizontal grid lines
            for i in 0...2 {
                let y = padTop + h * CGFloat(i) / 2.0
                var g = Path()
                g.move(to: CGPoint(x: padX, y: y))
                g.addLine(to: CGPoint(x: size.width - padX, y: y))
                ctx.stroke(g, with: .color(Color.gray.opacity(0.14)), style: StrokeStyle(lineWidth: 0.8, dash: [4, 4]))
            }

            guard !points.isEmpty else { return }
            let maxVal = max(points.map { $0.value }.max() ?? 1, 1.0)
            let cgPts: [CGPoint] = points.map { pt in
                CGPoint(
                    x: padX + w * CGFloat(pt.xFraction),
                    y: padTop + h * (1.0 - CGFloat(pt.value / maxVal))
                )
            }

            if cgPts.count == 1 {
                let p = cgPts[0]
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(accent))
                return
            }

            var linePath = Path()
            linePath.move(to: cgPts[0])
            for i in 1..<cgPts.count {
                let prev = cgPts[i - 1]
                let curr = cgPts[i]
                let midX = (prev.x + curr.x) / 2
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
                    Gradient(colors: [accent.opacity(0.28), accent.opacity(0.02)]),
                    startPoint: CGPoint(x: 0, y: padTop),
                    endPoint: CGPoint(x: 0, y: size.height - padBot)
                )
            )
            ctx.stroke(linePath, with: .color(accent), style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round))

            if let peak = cgPts.min(by: { $0.y < $1.y }) {
                ctx.fill(Path(ellipseIn: CGRect(x: peak.x - 4.5, y: peak.y - 4.5, width: 9, height: 9)), with: .color(.white))
                ctx.stroke(Path(ellipseIn: CGRect(x: peak.x - 4.5, y: peak.y - 4.5, width: 9, height: 9)), with: .color(accent), lineWidth: 2.2)
            }
        }
    }
}

// MARK: - Animated Liquid Wave Budget Gauge (Stats Page)

struct LiquidWaveBudgetGauge: View {
    let remainingRatio: Double // 0..1
    let isOverBudget: Bool
    let centerTitle: String
    let centerAmount: String
    let accent: Color
    var size: CGFloat = 152

    private var waveColor: Color {
        isOverBudget ? Color(hex: "#DC6E79") : accent
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let phase: Double = timeline.date.timeIntervalSinceReferenceDate * 2.2
            gaugeContent(phase: phase)
        }
    }

    private func gaugeContent(phase: Double) -> some View {
        ZStack {
            Canvas { ctx, canvasSize in
                drawGauge(ctx: &ctx, canvasSize: canvasSize, phase: phase)
            }
            .overlay(
                Circle()
                    .stroke(waveColor.opacity(0.28), lineWidth: 2)
                    .padding(2)
            )
            centerLabels
        }
        .frame(width: size, height: size)
    }

    private var centerLabels: some View {
        VStack(spacing: 4) {
            Text(centerTitle)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(remainingRatio > 0.52 ? .white.opacity(0.92) : Color(hex: "#5A6078"))
            Text(centerAmount)
                .font(.system(size: 17, weight: .bold).monospacedDigit())
                .foregroundColor(remainingRatio > 0.45 ? .white : Color(hex: "#1F2237"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
    }

    private func drawGauge(ctx: inout GraphicsContext, canvasSize: CGSize, phase: Double) {
        let rect = CGRect(origin: .zero, size: canvasSize)
        let circle = Path(ellipseIn: rect.insetBy(dx: 3, dy: 3))

        ctx.fill(circle, with: .color(waveColor.opacity(0.08)))
        ctx.clip(to: circle)

        let fillLevel: Double = min(max(remainingRatio, 0.08), 0.94)
        let heightD: Double = Double(canvasSize.height)
        let waterY: Double = heightD * (1.0 - fillLevel)

        let back = makeWavePath(
            canvasSize: canvasSize,
            waterY: waterY,
            phase: phase * 0.8 + 1.4,
            frequency: 2.0,
            amplitude: 5.0
        )
        ctx.fill(back, with: .color(waveColor.opacity(0.24)))

        let front = makeWavePath(
            canvasSize: canvasSize,
            waterY: waterY,
            phase: phase,
            frequency: 2.1,
            amplitude: 5.5
        )
        let gradient = Gradient(colors: [waveColor.opacity(0.45), waveColor.opacity(0.75)])
        ctx.fill(
            front,
            with: .linearGradient(
                gradient,
                startPoint: CGPoint(x: 0, y: CGFloat(waterY)),
                endPoint: CGPoint(x: 0, y: canvasSize.height)
            )
        )
    }

    private func makeWavePath(
        canvasSize: CGSize,
        waterY: Double,
        phase: Double,
        frequency: Double,
        amplitude: Double
    ) -> Path {
        let widthD: Double = max(1.0, Double(canvasSize.width))
        var path = Path()
        path.move(to: CGPoint(x: 0, y: canvasSize.height))
        var x: Double = 0.0
        while x <= widthD {
            let progress: Double = x / widthD
            let angle: Double = progress * Double.pi * frequency + phase
            let y: Double = waterY + sin(angle) * amplitude
            path.addLine(to: CGPoint(x: CGFloat(x), y: CGFloat(y)))
            x += 3.0
        }
        path.addLine(to: CGPoint(x: canvasSize.width, y: canvasSize.height))
        path.closeSubpath()
        return path
    }
}
