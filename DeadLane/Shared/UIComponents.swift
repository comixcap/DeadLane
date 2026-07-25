//
//  UIComponents.swift
//  DeadLane
//
//  Reusable apocalypse-themed UI: outlined titles, moody background, native
//  coin, steel panels & buttons, toggles, status pills, soldier avatar.
//

import SwiftUI

// MARK: - Outlined title text
struct OutlinedText: View {
    let text: String
    var size: CGFloat = 34
    var fill: Color = ColorPalette.bone
    var outline: Color = ColorPalette.bloodDeep
    var lineWidth: CGFloat = 2.5

    private var font: Font { .system(size: size, weight: .black, design: .rounded) }

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                let a = Double(i) / 8 * 2 * .pi
                Text(text).font(font).foregroundColor(outline)
                    .multilineTextAlignment(.center)
                    .offset(x: CGFloat(cos(a)) * lineWidth, y: CGFloat(sin(a)) * lineWidth)
            }
            Text(text).font(font).foregroundColor(fill)
                .multilineTextAlignment(.center)
        }
        .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 2)
    }
}

// MARK: - App background (apocalyptic dusk + skyline silhouette + vignette)
struct AppBackground: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                ColorPalette.skyGradient
                // faint toxic haze near the horizon
                RadialGradient(colors: [ColorPalette.toxicDeep.opacity(0.22), .clear],
                               center: .init(x: 0.5, y: 0.62), startRadius: 0, endRadius: w * 0.8)
                // ruined skyline silhouette
                Skyline()
                    .fill(Color.black.opacity(0.45))
                    .frame(height: h * 0.18)
                    .frame(maxHeight: .infinity, alignment: .center)
                    .offset(y: h * 0.06)
                // vignette
                RadialGradient(colors: [.clear, .black.opacity(0.45)],
                               center: .center, startRadius: w * 0.35, endRadius: w * 0.9)
            }
            .frame(width: w, height: h)
        }
        .ignoresSafeArea()
    }
}

/// A jagged ruined-city skyline silhouette.
struct Skyline: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        let n = 14
        var rng = SeededRNG(seed: 42)
        for i in 0...n {
            let x = r.minX + r.width * CGFloat(i) / CGFloat(n)
            let hFrac = 0.25 + rng.double() * 0.7
            let top = r.maxY - r.height * CGFloat(hFrac)
            p.addLine(to: CGPoint(x: x, y: top))
            p.addLine(to: CGPoint(x: x + r.width / CGFloat(n) * 0.5, y: top))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Native coin (gold salvage token)
struct CoinIcon: View {
    var size: CGFloat = 24
    var body: some View {
        ZStack {
            Circle().fill(ColorPalette.amberGradient)
            Circle().stroke(ColorPalette.amberDeep, lineWidth: size * 0.09)
            Circle().fill(.clear).frame(width: size * 0.62, height: size * 0.62)
                .overlay(Circle().stroke(ColorPalette.amberDeep.opacity(0.7), lineWidth: size * 0.05))
            Text("$")
                .font(.system(size: size * 0.5, weight: .black, design: .rounded))
                .foregroundColor(ColorPalette.amberDeep)
            Circle().fill(.white.opacity(0.4))
                .frame(width: size * 0.18, height: size * 0.18)
                .offset(x: -size * 0.18, y: -size * 0.2)
        }
        .frame(width: size, height: size)
    }
}

struct CoinPill: View {
    let amount: Int
    var body: some View {
        HStack(spacing: 7) {
            CoinIcon(size: 22)
            Text(fmt(amount))
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundColor(ColorPalette.amber)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 13).padding(.vertical, 7)
        .background(Capsule().fill(ColorPalette.panelBot.opacity(0.9)))
        .overlay(Capsule().stroke(ColorPalette.amber.opacity(0.6), lineWidth: 1.5))
    }
}

// MARK: - Bouncy button style
struct BouncyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

// MARK: - Steel card modifier
struct SteelCard: ViewModifier {
    var corner: CGFloat = 18
    var lineWidth: CGFloat = 2
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(ColorPalette.panelGradient))
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(.white.opacity(0.06), lineWidth: 1).padding(2))
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(ColorPalette.panelBorder, lineWidth: lineWidth))
            .shadow(color: .black.opacity(0.3), radius: 6, y: 4)
    }
}
extension View {
    func steelCard(corner: CGFloat = 18, lineWidth: CGFloat = 2) -> some View {
        modifier(SteelCard(corner: corner, lineWidth: lineWidth))
    }
}

// MARK: - Primary button
enum ButtonKind { case toxic, amber, blood, dark }

struct PrimaryButton: View {
    let title: String
    var icon: String? = nil
    var kind: ButtonKind = .toxic
    var fontSize: CGFloat = 22
    var action: () -> Void

    var body: some View {
        Button {
            SoundManager.shared.play(.click)
            SoundManager.shared.haptic(.light)
            action()
        } label: {
            HStack(spacing: 10) {
                if let icon { Image(systemName: icon).font(.system(size: fontSize * 0.92, weight: .heavy)) }
                Text(title).font(.system(size: fontSize, weight: .black, design: .rounded))
            }
            .foregroundColor(fg)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                ZStack {
                    Capsule().fill(background)
                    Capsule().stroke(.white.opacity(0.35), lineWidth: 1.5).padding(2)
                }
            )
            .overlay(Capsule().stroke(stroke, lineWidth: 3))
            .shadow(color: stroke.opacity(0.55), radius: 0, x: 0, y: 5)
        }
        .buttonStyle(BouncyStyle())
    }

    private var background: LinearGradient {
        switch kind {
        case .toxic: return ColorPalette.toxicGradient
        case .amber: return ColorPalette.amberGradient
        case .blood: return ColorPalette.bloodGradient
        case .dark:  return ColorPalette.panelGradient
        }
    }
    private var stroke: Color {
        switch kind {
        case .toxic: return ColorPalette.toxicDeep
        case .amber: return ColorPalette.amberDeep
        case .blood: return ColorPalette.bloodDeep
        case .dark:  return .black.opacity(0.6)
        }
    }
    private var fg: Color {
        switch kind {
        case .amber: return ColorPalette.panelBot
        default:     return ColorPalette.bone
        }
    }
}

// MARK: - Circular icon button
struct IconButton: View {
    let icon: String
    var bg: Color = ColorPalette.panelBot
    var fg: Color = ColorPalette.bone
    var size: CGFloat = 46
    var action: () -> Void

    var body: some View {
        Button {
            SoundManager.shared.play(.click)
            SoundManager.shared.haptic(.light)
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundColor(fg)
                .frame(width: size, height: size)
                .background(Circle().fill(bg.opacity(0.92)))
                .overlay(Circle().stroke(ColorPalette.panelBorder, lineWidth: 1.5))
        }
        .buttonStyle(BouncyStyle())
    }
}

// MARK: - Screen header (back + outlined title)
struct ScreenHeader: View {
    let title: String
    var onBack: (() -> Void)?
    var titleSize: CGFloat = 30

    var body: some View {
        ZStack {
            OutlinedText(text: title, size: titleSize, fill: ColorPalette.amber,
                         outline: ColorPalette.amberDeep, lineWidth: 2.5)
            if let onBack {
                HStack {
                    IconButton(icon: "chevron.left") { onBack() }
                    Spacer()
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Stars row
struct StarsRow: View {
    let count: Int
    var total: Int = 3
    var size: CGFloat = 18
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<total, id: \.self) { i in
                Image(systemName: i < count ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundColor(i < count ? ColorPalette.amber : ColorPalette.bone.opacity(0.35))
            }
        }
    }
}

// MARK: - Status pills (shop / upgrades)
struct StatusPill<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(.horizontal, 13)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(ColorPalette.panelInner))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(ColorPalette.panelBorder, lineWidth: 1.5))
    }
}
struct PricePill: View {
    let amount: Int
    var body: some View {
        StatusPill {
            HStack(spacing: 5) {
                Text(fmt(amount)).font(.system(size: 15, weight: .black, design: .rounded)).foregroundColor(ColorPalette.amber)
                CoinIcon(size: 17)
            }
        }
    }
}
struct LabelPill: View {
    let text: String
    var color: Color
    var body: some View {
        StatusPill {
            Text(text).font(.system(size: 13, weight: .black, design: .rounded)).foregroundColor(color)
        }
    }
}
struct LockPill: View {
    var text: String? = nil
    var body: some View {
        StatusPill {
            HStack(spacing: 5) {
                Image(systemName: "lock.fill").font(.system(size: 13, weight: .black))
                if let text { Text(text).font(.system(size: 13, weight: .black, design: .rounded)) }
            }
            .foregroundColor(ColorPalette.lockGrey)
        }
    }
}

// MARK: - Steel toggle (amber OFF / green ON)
struct SteelToggle: View {
    @Binding var isOn: Bool
    var body: some View {
        Button {
            SoundManager.shared.haptic(.light)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { isOn.toggle() }
            if isOn { SoundManager.shared.play(.click) }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? AnyShapeStyle(ColorPalette.toxicGradient) : AnyShapeStyle(ColorPalette.panelGradient))
                    .frame(width: 80, height: 42)
                    .overlay(Capsule().stroke(.black.opacity(0.3), lineWidth: 2))
                    .overlay(
                        Text(isOn ? "ON" : "OFF")
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .foregroundColor(isOn ? ColorPalette.panelBot : ColorPalette.textMuted)
                            .padding(isOn ? .leading : .trailing, 12)
                            .frame(width: 80, alignment: isOn ? .leading : .trailing)
                    )
                Circle().fill(ColorPalette.bone).frame(width: 34, height: 34).padding(4)
                    .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
            }
        }
        .buttonStyle(BouncyStyle())
    }
}

// (SoldierAvatar + drawSoldier/drawZombie live in Features/Game/GameField.swift,
//  shared across the field, Shop/Home avatars, Loader and Onboarding art.)
