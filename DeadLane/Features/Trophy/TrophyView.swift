//
//  TrophyView.swift
//  DeadLane
//
//  Achievements — all wired to real DataManager stats.
//

import SwiftUI

struct TrophyView: View {
    @EnvironmentObject var data: DataManager
    @EnvironmentObject var router: AppRouter

    private var earnedCount: Int { GameContent.achievements.filter { data.hasAchievement($0.id) }.count }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 10) {
                ScreenHeader(title: "MEDALS", onBack: { router.home() })
                    .padding(.horizontal, 16).padding(.top, 8)

                Text("\(earnedCount) / \(GameContent.achievements.count) UNLOCKED")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundColor(ColorPalette.textMuted)

                ScrollView(showsIndicators: false) {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        VStack(spacing: 12) {
                            ForEach(GameContent.achievements) { a in
                                TrophyRow(a: a, earned: data.hasAchievement(a.id))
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
}

struct TrophyRow: View {
    let a: AchievementDef
    let earned: Bool

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(earned ? AnyShapeStyle(ColorPalette.amberGradient) : AnyShapeStyle(ColorPalette.panelInner))
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(earned ? ColorPalette.amberDeep : ColorPalette.panelBorder, lineWidth: 2)
                Image(systemName: earned ? a.icon : "lock.fill")
                    .font(.system(size: 24, weight: .black))
                    .foregroundColor(earned ? ColorPalette.panelBot : ColorPalette.lockGrey)
            }
            .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 3) {
                Text(a.name)
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundColor(earned ? ColorPalette.bone : ColorPalette.lockGrey)
                Text(a.detail)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(ColorPalette.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: earned ? "checkmark.seal.fill" : "circle")
                .font(.system(size: 26, weight: .black))
                .foregroundColor(earned ? ColorPalette.statusGreen : ColorPalette.bone.opacity(0.2))
        }
        .padding(.horizontal, 12).padding(.vertical, 12)
        .steelCard()
    }
}
