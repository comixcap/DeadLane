//
//  SettingsView.swift
//  DeadLane
//
//  Music / Sound toggles (real & persisted) + reset progress.
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var data: DataManager
    @EnvironmentObject var router: AppRouter
    @ObservedObject private var sound = SoundManager.shared
    @State private var showResetConfirm = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                ScreenHeader(title: "SETTINGS", onBack: { router.home() })
                    .padding(.horizontal, 16).padding(.top, 8)

                Spacer()

                VStack(spacing: 16) {
                    SettingCard(label: "MUSIC", icon: "music.note", isOn: $sound.musicOn)
                    SettingCard(label: "SOUND", icon: "speaker.wave.2.fill", isOn: $sound.soundOn)
                }
                .padding(.horizontal, 22)
                .frame(maxWidth: 480)

                Spacer()

                Button {
                    SoundManager.shared.play(.click)
                    showResetConfirm = true
                } label: {
                    Label("Reset Progress", systemImage: "trash.fill")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundColor(ColorPalette.bone.opacity(0.9))
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .background(Capsule().fill(ColorPalette.blood.opacity(0.35)))
                        .overlay(Capsule().stroke(ColorPalette.blood.opacity(0.6), lineWidth: 1.5))
                }
                .padding(.bottom, 40)
            }
        }
        .alert("Reset all progress?", isPresented: $showResetConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) {
                data.resetProgress(); SoundManager.shared.notify(.warning)
            }
        } message: { Text("This clears levels, coins, skins and upgrades.") }
    }
}

struct SettingCard: View {
    let label: String
    let icon: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .black))
                .foregroundColor(ColorPalette.amber)
                .frame(width: 34)
            Text(label)
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundColor(ColorPalette.bone)
            Spacer()
            SteelToggle(isOn: $isOn)
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .steelCard()
    }
}
