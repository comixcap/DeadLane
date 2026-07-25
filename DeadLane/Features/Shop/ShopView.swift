//
//  ShopView.swift
//  DeadLane
//
//  Squad skins — buy with coins, equip. Coming-soon skins unlock by clearing
//  a milestone level. All previews drawn natively from the skin colour set.
//

import SwiftUI

struct ShopView: View {
    @EnvironmentObject var data: DataManager
    @EnvironmentObject var router: AppRouter

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 10) {
                ScreenHeader(title: "SQUAD", onBack: { router.home() })
                    .padding(.horizontal, 16).padding(.top, 8)
                CoinPill(amount: data.coins)

                ScrollView(showsIndicators: false) {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        VStack(spacing: 12) {
                            ForEach(GameContent.skins) { skin in
                                SkinRow(skin: skin) { handleTap(skin) }
                            }
                        }
                        .frame(maxWidth: 560)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 110)
                }
            }
        }
    }

    private func handleTap(_ skin: SkinDef) {
        if skin.isComingSoon && !data.isSkinReleased(skin) {
            SoundManager.shared.play(.blocked); return
        }
        if data.isSkinOwned(skin.id) {
            data.equip(skin.id)
            SoundManager.shared.play(.click); SoundManager.shared.haptic(.medium)
        } else if data.buySkin(skin) {
            data.equip(skin.id)
            SoundManager.shared.play(.purchase); SoundManager.shared.notify(.success)
        } else {
            SoundManager.shared.play(.error); SoundManager.shared.notify(.error)
        }
    }
}

struct SkinRow: View {
    let skin: SkinDef
    let action: () -> Void
    @EnvironmentObject var data: DataManager

    private var owned: Bool { data.isSkinOwned(skin.id) }
    private var equipped: Bool { data.equippedSkin == skin.id }
    private var released: Bool { data.isSkinReleased(skin) }

    var body: some View {
        Button {
            SoundManager.shared.haptic(.light)
            action()
        } label: {
            HStack(spacing: 14) {
                SoldierAvatar(skin: skin, size: 56)
                    .saturation(released ? 1 : 0.15)
                    .opacity(released ? 1 : 0.5)
                    .frame(width: 60, height: 60)

                Text(skin.name.uppercased())
                    .font(.system(size: 19, weight: .black, design: .rounded))
                    .foregroundColor(released ? ColorPalette.bone : ColorPalette.lockGrey)
                    .lineLimit(1).minimumScaleFactor(0.7)

                Spacer(minLength: 4)

                status
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .steelCard()
        }
        .buttonStyle(BouncyStyle())
    }

    @ViewBuilder private var status: some View {
        if skin.isComingSoon && !released {
            LockPill(text: "LVL \(skin.unlockLevel)")
        } else if equipped {
            LabelPill(text: "EQUIPPED", color: ColorPalette.statusGreen)
        } else if owned {
            LabelPill(text: "EQUIP", color: ColorPalette.amber)
        } else {
            PricePill(amount: skin.price)
        }
    }
}
