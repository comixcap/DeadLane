//
//  OnboardingView.swift
//  DeadLane
//
//  Three themed tutorial slides with native Canvas art. No swipes — a button
//  advances. Fully adaptive (iPhone SE -> iPad).
//

import SwiftUI

struct OnboardingView: View {
    @Binding var showOnboarding: Bool
    @State private var page = 0
    @State private var appear = false

    private let slides: [(title: String, subtitle: String)] = [
        ("PICK YOUR LANE", "Drag to slide your squad across the bridge and choose the better gate."),
        ("GROW THE SQUAD", "Green gates add and multiply survivors. Avoid the red ones."),
        ("CRUSH THE HORDE", "Outgun the zombie waves and take down the boss to win."),
    ]
    private var isLast: Bool { page == slides.count - 1 }

    var body: some View {
        ZStack {
            AppBackground()
            GeometryReader { geo in
                let W = geo.size.width
                let H = geo.size.height
                let titleSize = min(max(W * 0.085, 26), 40)

                VStack(spacing: 0) {
                    Spacer(minLength: 10)

                    OutlinedText(text: slides[page].title, size: titleSize,
                                 fill: ColorPalette.toxic, outline: ColorPalette.toxicDeep, lineWidth: 2.5)

                    Spacer(minLength: 10)

                    OnboardingArt(index: page)
                        .frame(maxWidth: min(W - 48, 460))
                        .frame(height: H * 0.40)
                        .scaleEffect(appear ? 1 : 0.92)
                        .opacity(appear ? 1 : 0)

                    Spacer(minLength: 12)

                    Text(slides[page].subtitle)
                        .font(.system(size: min(max(W * 0.045, 15), 20), weight: .bold, design: .rounded))
                        .foregroundColor(ColorPalette.bone.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: min(W - 56, 460))

                    Spacer(minLength: 16)

                    // page dots
                    HStack(spacing: 8) {
                        ForEach(0..<slides.count, id: \.self) { i in
                            Capsule()
                                .fill(i == page ? ColorPalette.toxic : ColorPalette.bone.opacity(0.3))
                                .frame(width: i == page ? 22 : 8, height: 8)
                        }
                    }

                    Spacer(minLength: 16)

                    PrimaryButton(title: isLast ? "ENTER" : "NEXT",
                                  icon: isLast ? "play.fill" : "arrow.right",
                                  kind: isLast ? .toxic : .amber) {
                        if isLast { close() } else { advance() }
                    }
                    .frame(maxWidth: min(W - 80, 320))

                    Spacer(minLength: 22)
                }
                .frame(width: W, height: H)
            }
        }
        .onAppear { animateIn(0.12) }
    }

    private func advance() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { page += 1 }
        animateIn(0.05)
    }
    private func close() {
        withAnimation(.easeOut(duration: 0.3)) { showOnboarding = false }
    }
    private func animateIn(_ delay: Double) {
        appear = false
        withAnimation(.spring(response: 0.55, dampingFraction: 0.7).delay(delay)) { appear = true }
    }
}

// MARK: - Native tutorial art
struct OnboardingArt: View {
    let index: Int
    var body: some View {
        Canvas { ctx, size in
            let W = size.width, H = size.height
            // common: a short bridge strip
            let deck = Path(roundedRect: CGRect(x: W * 0.12, y: H * 0.2, width: W * 0.76, height: H * 0.7), cornerRadius: 16)
            ctx.fill(deck, with: .linearGradient(Gradient(colors: [ColorPalette.roadDark, ColorPalette.road]),
                                                 startPoint: CGPoint(x: 0, y: H * 0.2), endPoint: CGPoint(x: 0, y: H * 0.9)))
            ctx.stroke(deck, with: .color(ColorPalette.railDark), lineWidth: 4)

            switch index {
            case 0: art0(&ctx, W, H)
            case 1: art1(&ctx, W, H)
            default: art2(&ctx, W, H)
            }
        }
    }

    private func art0(_ ctx: inout GraphicsContext, _ W: CGFloat, _ H: CGFloat) {
        // gate pair at top
        let gy = H * 0.32
        gate(&ctx, CGRect(x: W * 0.16, y: gy, width: W * 0.32, height: H * 0.13), "×2", ColorPalette.gateMul)
        gate(&ctx, CGRect(x: W * 0.52, y: gy, width: W * 0.32, height: H * 0.13), "÷2", ColorPalette.gateBad)
        // squad below + arrow
        drawSoldier(ctx: &ctx, center: CGPoint(x: W * 0.32, y: H * 0.72), scale: 1.3, skin: GameContent.skin(0))
        let arrow = ctx.resolve(Text("⇄").font(.system(size: 34, weight: .black)).foregroundColor(ColorPalette.amber))
        ctx.draw(arrow, at: CGPoint(x: W * 0.5, y: H * 0.72), anchor: .center)
    }

    private func art1(_ ctx: inout GraphicsContext, _ W: CGFloat, _ H: CGFloat) {
        // small squad -> plus -> big squad
        drawSoldier(ctx: &ctx, center: CGPoint(x: W * 0.26, y: H * 0.6), scale: 1.2, skin: GameContent.skin(0))
        let plus = ctx.resolve(Text("+").font(.system(size: 40, weight: .black, design: .rounded)).foregroundColor(ColorPalette.gateGood))
        ctx.draw(plus, at: CGPoint(x: W * 0.44, y: H * 0.58), anchor: .center)
        let pts: [(CGFloat, CGFloat)] = [(0.62, 0.5), (0.72, 0.62), (0.58, 0.68), (0.7, 0.78), (0.66, 0.56), (0.78, 0.7)]
        for (px, py) in pts {
            drawSoldier(ctx: &ctx, center: CGPoint(x: W * px, y: H * py), scale: 0.9, skin: GameContent.skin(0))
        }
    }

    private func art2(_ ctx: inout GraphicsContext, _ W: CGFloat, _ H: CGFloat) {
        // boss top, squad firing
        drawZombie(&ctx, CGPoint(x: W * 0.5, y: H * 0.42), scale: 1.6, boss: true)
        for px in [0.34, 0.5, 0.66] {
            drawSoldier(ctx: &ctx, center: CGPoint(x: W * CGFloat(px), y: H * 0.78), scale: 1.0, skin: GameContent.skin(0))
            var tracer = Path()
            tracer.move(to: CGPoint(x: W * CGFloat(px), y: H * 0.7))
            tracer.addLine(to: CGPoint(x: W * 0.5, y: H * 0.48))
            ctx.stroke(tracer, with: .color(ColorPalette.amber.opacity(0.8)), lineWidth: 2)
        }
    }

    private func gate(_ ctx: inout GraphicsContext, _ rect: CGRect, _ text: String, _ color: Color) {
        ctx.fill(Path(roundedRect: rect, cornerRadius: 8), with: .color(color.opacity(0.45)))
        ctx.fill(Path(roundedRect: CGRect(x: rect.minX, y: rect.minY - 4, width: rect.width, height: 6), cornerRadius: 3), with: .color(color))
        ctx.stroke(Path(roundedRect: rect, cornerRadius: 8), with: .color(color), lineWidth: 2)
        let t = ctx.resolve(Text(text).font(.system(size: rect.height * 0.5, weight: .black, design: .rounded)).foregroundColor(.white))
        ctx.draw(t, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
    }
}
