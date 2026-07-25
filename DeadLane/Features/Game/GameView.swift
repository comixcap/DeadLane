//
//  GameView.swift
//  DeadLane
//
//  Hosts the Canvas battlefield, the drag-to-steer layer, the HUD and the
//  win / lose / pause popups. The squad follows the player's finger across
//  the bridge. Result is committed to DataManager exactly once.
//

import SwiftUI

struct GameView: View {
    let levelId: Int
    @StateObject private var engine: GameEngine
    @EnvironmentObject var data: DataManager
    @EnvironmentObject var router: AppRouter
    @Environment(\.scenePhase) private var scenePhase
    @State private var didApply = false

    init(levelId: Int) {
        self.levelId = levelId
        _engine = StateObject(wrappedValue: GameEngine(levelId: levelId))
    }

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let botW = min(W * 0.82, 520)
            let roadLeft = W / 2 - botW / 2

            ZStack {
                GameField(engine: engine, skin: data.equippedSkinDef)
                    .ignoresSafeArea()

                // drag-to-steer (finger x -> squad x, absolute & forgiving)
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                let nx = (v.location.x - roadLeft) / botW
                                engine.targetX = min(0.9, max(0.1, nx))
                            }
                    )
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    hud
                    Spacer()
                }

                if engine.phase == .paused { PausePopup(engine: engine) }
                if engine.phase == .won { WinPopup(engine: engine, levelId: levelId) }
                if engine.phase == .lost { LosePopup() }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear { engine.configure(with: data) }
        .onDisappear { engine.stop() }
        .onChange(of: engine.phase) { phase in
            if phase == .won && !didApply {
                didApply = true
                data.completeLevel(id: levelId, stars: engine.resultStars, awardedCoins: engine.resultCoins)
                data.recordRun(maxSquad: engine.runMaxSquad)
            } else if phase == .lost && !didApply {
                didApply = true
                data.recordRun(maxSquad: engine.runMaxSquad)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background { engine.pause() }
        }
    }

    // MARK: - HUD
    private var hud: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top) {
                CoinPill(amount: data.coins)
                Spacer()
                HStack(spacing: 10) {
                    HUDButton(icon: "arrow.clockwise") { engine.pause(); router.replay() }
                    HUDButton(icon: "pause.fill") { engine.pause() }
                }
            }
            // squad readout
            HStack(spacing: 8) {
                Image(systemName: "person.3.fill").font(.system(size: 16, weight: .black))
                    .foregroundColor(ColorPalette.toxic)
                Text("SQUAD \(fmt(engine.squad))")
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundColor(ColorPalette.bone)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 16).padding(.vertical, 7)
            .background(Capsule().fill(ColorPalette.panelBot.opacity(0.85)))
            .overlay(Capsule().stroke(ColorPalette.panelBorder, lineWidth: 1.5))

            // mode + progress to the boss (swarm: survive-the-wave timer)
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: engine.mode.icon).font(.system(size: 11, weight: .black))
                    Text("L\(levelId) · \(engine.mode.label)").font(.system(size: 11, weight: .black, design: .rounded)).lineLimit(1)
                }
                .foregroundColor(ColorPalette.amber)
                GeometryReader { pg in
                    ZStack(alignment: .leading) {
                        Capsule().fill(ColorPalette.panelInner)
                        Capsule().fill(ColorPalette.toxicGradient)
                            .frame(width: max(6, pg.size.width * CGFloat(engine.progress)))
                    }
                }
                .frame(height: 10)
                Image(systemName: "skull.fill")
                    .font(.system(size: 15, weight: .black))
                    .foregroundColor(ColorPalette.blood)
            }
        }
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .background(
            LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        )
    }
}

// MARK: - HUD round button
struct HUDButton: View {
    let icon: String
    let action: () -> Void
    var body: some View {
        Button {
            SoundManager.shared.play(.click); SoundManager.shared.haptic(.light)
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .black))
                .foregroundColor(ColorPalette.bone)
                .frame(width: 44, height: 44)
                .background(Circle().fill(ColorPalette.panelBot.opacity(0.9)))
                .overlay(Circle().stroke(ColorPalette.panelBorder, lineWidth: 1.5))
        }
        .buttonStyle(BouncyStyle())
    }
}

// MARK: - Popups
private struct PopupShell<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(spacing: 16) { content }
                .padding(28)
                .frame(maxWidth: 380)
                .steelCard(corner: 26, lineWidth: 2.5)
                .padding(.horizontal, 30)
        }
        .transition(.opacity)
    }
}

struct WinPopup: View {
    @ObservedObject var engine: GameEngine
    let levelId: Int
    @EnvironmentObject var router: AppRouter
    @State private var show = false

    var body: some View {
        PopupShell {
            OutlinedText(text: "MISSION CLEAR", size: 30, fill: ColorPalette.toxic,
                         outline: ColorPalette.toxicDeep, lineWidth: 2.5)
            StarsRow(count: engine.resultStars, size: 34)
                .scaleEffect(show ? 1 : 0.4)
                .animation(.spring(response: 0.5, dampingFraction: 0.5), value: show)

            HStack(spacing: 8) {
                CoinIcon(size: 26)
                Text("+\(fmt(engine.resultCoins))")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundColor(ColorPalette.amber)
            }
            .padding(.horizontal, 22).frame(height: 56)
            .background(Capsule().fill(ColorPalette.panelInner))

            PrimaryButton(title: levelId < GameContent.totalLevels ? "NEXT" : "LEVELS",
                          icon: "arrow.right", kind: .toxic) {
                if levelId < GameContent.totalLevels { router.nextLevel() } else { router.toLevels() }
            }
            PrimaryButton(title: "HOME", icon: "house.fill", kind: .dark) { router.home() }
        }
        .onAppear { show = true }
    }
}

struct LosePopup: View {
    @EnvironmentObject var router: AppRouter
    var body: some View {
        PopupShell {
            OutlinedText(text: "OVERRUN", size: 32, fill: ColorPalette.blood,
                         outline: ColorPalette.bloodDeep, lineWidth: 2.5)
            Text("The horde broke through.")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(ColorPalette.textMuted)
                .padding(.bottom, 6)
            PrimaryButton(title: "RETRY", icon: "arrow.clockwise", kind: .amber) { router.replay() }
            PrimaryButton(title: "HOME", icon: "house.fill", kind: .dark) { router.home() }
        }
    }
}

struct PausePopup: View {
    @ObservedObject var engine: GameEngine
    @EnvironmentObject var router: AppRouter
    var body: some View {
        PopupShell {
            OutlinedText(text: "PAUSED", size: 32, fill: ColorPalette.amber,
                         outline: ColorPalette.amberDeep, lineWidth: 2.5)
                .padding(.bottom, 6)
            PrimaryButton(title: "RESUME", icon: "play.fill", kind: .toxic) { engine.resume() }
            PrimaryButton(title: "RETRY", icon: "arrow.clockwise", kind: .amber) { router.replay() }
            PrimaryButton(title: "HOME", icon: "house.fill", kind: .dark) { router.home() }
        }
    }
}
