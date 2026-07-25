//
//  LevelsView.swift
//  DeadLane
//
//  Mission select — 20 levels, unlocked in order, with earned stars.
//

import SwiftUI

struct LevelsView: View {
    @EnvironmentObject var data: DataManager
    @EnvironmentObject var router: AppRouter

    private let columns = [GridItem(.adaptive(minimum: 78, maximum: 110), spacing: 14)]

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 12) {
                ScreenHeader(title: "MISSIONS", onBack: { router.home() })
                    .padding(.horizontal, 16).padding(.top, 8)

                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(1...GameContent.totalLevels, id: \.self) { id in
                            LevelTile(
                                id: id,
                                unlocked: data.isLevelUnlocked(id),
                                completed: data.isCompleted(id),
                                stars: data.stars(id)
                            ) {
                                if data.isLevelUnlocked(id) {
                                    router.play(level: id)
                                } else {
                                    SoundManager.shared.play(.blocked)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
                    .padding(.bottom, 110)
                }
            }
        }
    }
}

struct LevelTile: View {
    let id: Int
    let unlocked: Bool
    let completed: Bool
    let stars: Int
    let action: () -> Void

    var body: some View {
        Button {
            SoundManager.shared.haptic(.light)
            action()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(unlocked ? ColorPalette.panelGradient
                                   : LinearGradient(colors: [ColorPalette.panelInner, ColorPalette.panelBot], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(unlocked ? ColorPalette.toxicDeep : ColorPalette.panelBorder, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 2)

                if unlocked {
                    VStack(spacing: 4) {
                        Image(systemName: GameContent.mode(id).icon)
                            .font(.system(size: 11, weight: .black))
                            .foregroundColor(ColorPalette.toxic)
                        OutlinedText(text: "\(id)", size: 22, fill: ColorPalette.bone,
                                     outline: ColorPalette.panelBot, lineWidth: 1.6)
                        if completed {
                            HStack(spacing: 2) {
                                ForEach(0..<3, id: \.self) { i in
                                    Image(systemName: i < stars ? "star.fill" : "star")
                                        .font(.system(size: 10, weight: .black))
                                        .foregroundColor(i < stars ? ColorPalette.amber : ColorPalette.bone.opacity(0.25))
                                }
                            }
                        } else {
                            Image(systemName: "chevron.right.circle.fill")
                                .font(.system(size: 14, weight: .black))
                                .foregroundColor(ColorPalette.toxic)
                        }
                    }
                } else {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 24, weight: .black))
                        .foregroundColor(ColorPalette.bone.opacity(0.35))
                }
            }
            .aspectRatio(0.9, contentMode: .fit)
        }
        .buttonStyle(BouncyStyle())
        .disabled(false)
    }
}
