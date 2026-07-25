//
//  LoaderView.swift
//  DeadLane
//
//  Themed intro: a glowing undead skull emblem breathing inside a rotating
//  biohazard ring — domain-specific, original, no app name shown. Art lives in
//  a fixed box and animates with transforms/Canvas only (adapts SE -> iPad).
//

import SwiftUI

struct LoaderView: View {
    @Environment(\.horizontalSizeClass) private var hSize
    private var isPad: Bool { hSize == .regular }

    @State private var progress: CGFloat = 0
    @State private var phrase = 0
    @State private var phraseTimer: Timer?

    private let phrases = [
        "Loading survivors…",
        "Scanning the dead…",
        "Locking the lanes…",
        "Arming the squad…",
        "Hold the line…"
    ]

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                Spacer()

                OutlinedText(text: "SURVIVE THE HORDE", size: isPad ? 40 : 30,
                             fill: ColorPalette.toxic, outline: ColorPalette.toxicDeep, lineWidth: 2.5)
                Text("HOLD THE LINE")
                    .font(.system(size: isPad ? 18 : 14, weight: .heavy, design: .rounded))
                    .foregroundColor(ColorPalette.amber).tracking(3).padding(.top, 4)

                Spacer().frame(height: isPad ? 40 : 26)

                CinematicScene()
                    .frame(width: isPad ? 460 : 340, height: isPad ? 300 : 220)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 20)

                Spacer().frame(height: isPad ? 40 : 28)

                Text(phrases[phrase])
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(ColorPalette.bone.opacity(0.9))
                    .transition(.opacity).id(phrase)

                Spacer()

                loadBar.frame(height: 14).padding(.horizontal, 44).padding(.bottom, 70)
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 4.5)) { progress = 1 }
            phraseTimer = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: true) { _ in
                Task { @MainActor in withAnimation(.easeInOut(duration: 0.3)) { phrase = (phrase + 1) % phrases.count } }
            }
        }
        .onDisappear { phraseTimer?.invalidate(); phraseTimer = nil }
    }

    private var loadBar: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(ColorPalette.panelInner).overlay(Capsule().stroke(ColorPalette.panelBorder, lineWidth: 1.5))
                Capsule().fill(ColorPalette.toxicGradient)
                    .frame(width: max(0, g.size.width * progress))
                    .shadow(color: ColorPalette.toxic.opacity(0.6), radius: 5)
            }
        }
    }
}

// MARK: - Cinematic intro scene (letterboxed, atmospheric — Canvas, animated)
struct CinematicScene: View {
    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let W = size.width, H = size.height
                let t = tl.date.timeIntervalSinceReferenceDate
                let barH = H * 0.13
                let groundY = H * 0.74               // where road meets sky

                // sky (dusk)
                ctx.fill(Path(CGRect(x: 0, y: 0, width: W, height: groundY)),
                         with: .linearGradient(Gradient(colors: [Color(hex: "23121A"), Color(hex: "3A2418"), Color(hex: "4A2E1A")]),
                                               startPoint: .zero, endPoint: CGPoint(x: 0, y: groundY)))

                // blood moon + halo + god rays
                let moonC = CGPoint(x: W * 0.5, y: groundY * 0.42), moonR = W * 0.15
                ctx.fill(Path(ellipseIn: CGRect(x: moonC.x - moonR * 2.4, y: moonC.y - moonR * 2.4, width: moonR * 4.8, height: moonR * 4.8)),
                         with: .radialGradient(Gradient(colors: [Color(hex: "C24A38").opacity(0.4), .clear]), center: moonC, startRadius: 0, endRadius: moonR * 2.4))
                for i in 0..<12 {
                    let a = Double(i) / 12 * 2 * .pi + t * 0.15
                    var ray = Path()
                    ray.move(to: CGPoint(x: moonC.x + CGFloat(cos(a)) * moonR * 0.8, y: moonC.y + CGFloat(sin(a)) * moonR * 0.8))
                    ray.addLine(to: CGPoint(x: moonC.x + CGFloat(cos(a - 0.04)) * W, y: moonC.y + CGFloat(sin(a - 0.04)) * W))
                    ray.addLine(to: CGPoint(x: moonC.x + CGFloat(cos(a + 0.04)) * W, y: moonC.y + CGFloat(sin(a + 0.04)) * W))
                    ray.closeSubpath()
                    ctx.fill(ray, with: .color(Color(hex: "E0764A").opacity(0.04)))
                }
                ctx.fill(Path(ellipseIn: CGRect(x: moonC.x - moonR, y: moonC.y - moonR, width: moonR * 2, height: moonR * 2)), with: .color(Color(hex: "C9543E")))
                ctx.fill(Path(ellipseIn: CGRect(x: moonC.x - moonR * 0.5, y: moonC.y - moonR * 0.7, width: moonR * 0.4, height: moonR * 0.4)), with: .color(Color(hex: "A8402E").opacity(0.6)))
                ctx.fill(Path(ellipseIn: CGRect(x: moonC.x + moonR * 0.2, y: moonC.y - moonR * 0.1, width: moonR * 0.5, height: moonR * 0.5)), with: .color(Color(hex: "A8402E").opacity(0.5)))

                // ruined skyline silhouette along the horizon
                var sky = Path(); sky.move(to: CGPoint(x: 0, y: groundY))
                var rng = SeededRNG(seed: 7); var bx: CGFloat = 0
                while bx < W {
                    let bw = W * (0.04 + rng.double() * 0.05); let bh = groundY * (0.12 + rng.double() * 0.32)
                    sky.addLine(to: CGPoint(x: bx, y: groundY - bh)); sky.addLine(to: CGPoint(x: bx + bw, y: groundY - bh)); bx += bw
                }
                sky.addLine(to: CGPoint(x: W, y: groundY)); sky.closeSubpath()
                ctx.fill(sky, with: .color(Color(hex: "140C10")))

                // ground (road)
                ctx.fill(Path(CGRect(x: 0, y: groundY, width: W, height: H - groundY)),
                         with: .linearGradient(Gradient(colors: [Color(hex: "241A14"), Color(hex: "0E0A08")]), startPoint: CGPoint(x: 0, y: groundY), endPoint: CGPoint(x: 0, y: H)))
                // fog band over the horizon
                ctx.fill(Path(CGRect(x: 0, y: groundY - H * 0.06, width: W, height: H * 0.16)),
                         with: .linearGradient(Gradient(colors: [Color(hex: "6A4A38").opacity(0.0), Color(hex: "6A4A38").opacity(0.28), .clear]), startPoint: CGPoint(x: 0, y: groundY - H * 0.06), endPoint: CGPoint(x: 0, y: groundY + H * 0.1)))

                // drifting embers
                var er = SeededRNG(seed: 21)
                for _ in 0..<14 {
                    let ex = CGFloat(er.double()) * W
                    let span = H * 0.6; let phase = er.double()
                    let ey = groundY - CGFloat((t * 0.04 + phase).truncatingRemainder(dividingBy: 1)) * span
                    let sz = CGFloat(1 + er.double() * 2)
                    ctx.fill(Path(ellipseIn: CGRect(x: ex, y: ey, width: sz, height: sz)), with: .color(Color(hex: "F0934A").opacity(0.5)))
                }

                // hero squad silhouettes (backs to us, facing the moon), rim-lit
                for (i, fx) in [0.5, 0.38, 0.62, 0.3, 0.7].enumerated() {
                    let bobY = CGFloat(sin(t * 1.5 + Double(i))) * 1.2
                    heroSilhouette(&ctx, center: CGPoint(x: W * CGFloat(fx), y: groundY + H * 0.12 + bobY), s: (i == 0 ? 1.5 : 1.15) * (H / 220))
                }

                // cinematic letterbox bars
                ctx.fill(Path(CGRect(x: 0, y: 0, width: W, height: barH)), with: .color(.black))
                ctx.fill(Path(CGRect(x: 0, y: H - barH, width: W, height: barH)), with: .color(.black))
            }
        }
    }

    private func heroSilhouette(_ ctx: inout GraphicsContext, center c: CGPoint, s: CGFloat) {
        let dark = Color(hex: "0A0D08"), rim = ColorPalette.toxic.opacity(0.55)
        // long shadow
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 9 * s, y: c.y + 13 * s, width: 18 * s, height: 5 * s)), with: .color(.black.opacity(0.4)))
        // body + legs
        ctx.fill(Path(roundedRect: CGRect(x: c.x - 5.5 * s, y: c.y - 2 * s, width: 11 * s, height: 14 * s), cornerRadius: 3 * s), with: .color(dark))
        ctx.fill(Path(roundedRect: CGRect(x: c.x - 4 * s, y: c.y + 10 * s, width: 3 * s, height: 6 * s), cornerRadius: 1 * s), with: .color(dark))
        ctx.fill(Path(roundedRect: CGRect(x: c.x + 1 * s, y: c.y + 10 * s, width: 3 * s, height: 6 * s), cornerRadius: 1 * s), with: .color(dark))
        // rifle raised
        ctx.fill(Path(roundedRect: CGRect(x: c.x - 1 * s, y: c.y - 16 * s, width: 2 * s, height: 15 * s), cornerRadius: 1 * s), with: .color(dark))
        // helmet
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5 * s, y: c.y - 9 * s, width: 10 * s, height: 8 * s)), with: .color(dark))
        // rim light (backlit by the moon)
        var rl = Path(); rl.addArc(center: CGPoint(x: c.x, y: c.y - 5 * s), radius: 5 * s, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
        ctx.stroke(rl, with: .color(rim), lineWidth: 1.4)
        ctx.stroke(Path(roundedRect: CGRect(x: c.x - 5.5 * s, y: c.y - 2 * s, width: 11 * s, height: 6 * s), cornerRadius: 3 * s), with: .color(rim.opacity(0.4)), lineWidth: 1)
    }
}
