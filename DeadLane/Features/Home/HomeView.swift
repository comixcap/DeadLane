//
//  HomeView.swift
//  DeadLane
//
//  The hub: slogan + squad showcase, a big PLAY button to the level select,
//  and tiles for Shop / Upgrades / Trophies, plus Settings.
//

import SwiftUI

struct HomeView: View {
    @EnvironmentObject var data: DataManager
    @EnvironmentObject var router: AppRouter
    @Environment(\.horizontalSizeClass) private var hSize
    private var isPad: Bool { hSize == .regular }
    @State private var bob = false

    var body: some View {
        ZStack {
            AppBackground()
            GeometryReader { geo in
                let W = geo.size.width
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    VStack(spacing: 0) {
                        // top bar
                        HStack {
                            CoinPill(amount: data.coins)
                            Spacer()
                            IconButton(icon: "gearshape.fill") { router.go(.settings) }
                        }
                        .padding(.horizontal, 18).padding(.top, 8)

                        Spacer(minLength: 12)

                        OutlinedText(text: "SURVIVE THE HORDE", size: isPad ? 40 : min(W * 0.085, 33),
                                     fill: ColorPalette.toxic, outline: ColorPalette.toxicDeep, lineWidth: 2.5)
                        Text("HOLD THE LINE")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundColor(ColorPalette.amber).tracking(3).padding(.top, 4)

                        Spacer(minLength: 14)

                        squadShowcase

                        Spacer(minLength: 14)

                        // progress summary
                        Text("\(data.completedCount) / \(GameContent.totalLevels) MISSIONS CLEARED")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundColor(ColorPalette.textMuted)
                            .padding(.bottom, 10)

                        PrimaryButton(title: "PLAY", icon: "play.fill", kind: .toxic, fontSize: 26) {
                            router.toLevels()
                        }
                        .padding(.horizontal, 30)

                        HStack(spacing: 12) {
                            MenuTile(icon: "tshirt.fill", label: "SQUAD") { router.go(.shop) }
                            MenuTile(icon: "wrench.and.screwdriver.fill", label: "UPGRADE") { router.go(.upgrades) }
                            MenuTile(icon: "trophy.fill", label: "MEDALS") { router.go(.trophy) }
                        }
                        .padding(.horizontal, 22)
                        .padding(.top, 14)

                        Spacer(minLength: 18)
                    }
                    .frame(maxWidth: 540)
                    Spacer(minLength: 0)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { bob = true }
        }
    }

    private var squadShowcase: some View {
        let skin = data.equippedSkinDef
        return ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [ColorPalette.roadDark, ColorPalette.road],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: isPad ? 180 : 140)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(ColorPalette.railDark, lineWidth: 3))
            HStack(spacing: isPad ? 22 : 14) {
                ForEach(0..<3, id: \.self) { i in
                    SoldierAvatar(skin: skin, size: isPad ? 84 : 64)
                        .offset(y: bob ? (i == 1 ? -8 : -3) : (i == 1 ? 3 : 6))
                        .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true).delay(Double(i) * 0.15), value: bob)
                }
            }
        }
        .padding(.horizontal, 30)
    }
}

// MARK: - Menu tile
struct MenuTile: View {
    let icon: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button {
            SoundManager.shared.play(.click); SoundManager.shared.haptic(.light)
            action()
        } label: {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .black))
                    .foregroundColor(ColorPalette.amber)
                Text(label)
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(ColorPalette.bone)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .steelCard(corner: 16)
        }
        .buttonStyle(BouncyStyle())
    }
}
