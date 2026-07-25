//
//  UpgradesView.swift
//  DeadLane
//
//  Permanent upgrades with REAL gameplay effects (read by GameEngine).
//  Each can be levelled up to maxLevel; cost scales per level.
//

import SwiftUI

struct UpgradesView: View {
    @EnvironmentObject var data: DataManager
    @EnvironmentObject var router: AppRouter

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 10) {
                ScreenHeader(title: "UPGRADES", onBack: { router.home() })
                    .padding(.horizontal, 16).padding(.top, 8)
                CoinPill(amount: data.coins)

                ScrollView(showsIndicators: false) {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        VStack(spacing: 12) {
                            ForEach(GameContent.upgrades) { up in
                                UpgradeRow(up: up) { buy(up) }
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

    private func buy(_ up: UpgradeDef) {
        if data.buyUpgrade(up) {
            SoundManager.shared.play(.purchase); SoundManager.shared.notify(.success)
        } else {
            SoundManager.shared.play(.error); SoundManager.shared.notify(.error)
        }
    }
}

struct UpgradeRow: View {
    let up: UpgradeDef
    let action: () -> Void
    @EnvironmentObject var data: DataManager

    private var level: Int { data.upgradeLevel(up.id) }
    private var maxed: Bool { data.isUpgradeMaxed(up) }
    private var cost: Int { data.nextUpgradeCost(up) }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: up.icon)
                .font(.system(size: 26, weight: .black))
                .foregroundColor(ColorPalette.toxic)
                .frame(width: 54, height: 54)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(ColorPalette.panelInner))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(ColorPalette.panelBorder, lineWidth: 1.5))

            VStack(alignment: .leading, spacing: 4) {
                Text(up.name)
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundColor(ColorPalette.bone)
                Text(up.detail)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(ColorPalette.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                // level pips
                HStack(spacing: 4) {
                    ForEach(0..<up.maxLevel, id: \.self) { i in
                        Capsule()
                            .fill(i < level ? ColorPalette.toxic : ColorPalette.bone.opacity(0.18))
                            .frame(width: 16, height: 6)
                    }
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            buyButton
        }
        .padding(.horizontal, 12).padding(.vertical, 12)
        .steelCard()
    }

    @ViewBuilder private var buyButton: some View {
        Button {
            SoundManager.shared.haptic(.light)
            action()
        } label: {
            if maxed {
                LabelPill(text: "MAX", color: ColorPalette.statusGreen)
            } else {
                StatusPill {
                    HStack(spacing: 5) {
                        Text(fmt(cost)).font(.system(size: 15, weight: .black, design: .rounded))
                            .foregroundColor(data.canAfford(cost) ? ColorPalette.amber : ColorPalette.lockGrey)
                        CoinIcon(size: 17)
                    }
                }
            }
        }
        .buttonStyle(BouncyStyle())
        .disabled(maxed)
    }
}
