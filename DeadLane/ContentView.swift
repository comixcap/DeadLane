//
//  ContentView.swift
//  DeadLane
//
//  The Loader -> Onboarding -> Main gate (above the router), plus audio
//  lifecycle wiring. Mirrors the game-etalon pattern that fixes the
//  "onboarding skipped after loader" bug across SE / iPhone / iPad.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var data = DataManager()
    @StateObject private var router = AppRouter()
    @AppStorage("zr_onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var showOnboarding = false
    @State private var isLoading = true

    var body: some View {
        ZStack {
            RootView()
                .environmentObject(data)
                .environmentObject(router)
                .opacity(isLoading || showOnboarding ? 0 : 1)

            if showOnboarding && !isLoading {
                OnboardingView(showOnboarding: $showOnboarding)
                    .transition(.opacity)
                    .zIndex(1)
            }

            if isLoading {
                LoaderView()
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .onAppear {
            showOnboarding = !onboarded
            SoundManager.shared.start()
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.6) {
                withAnimation(.easeOut(duration: 0.5)) { isLoading = false }
            }
        }
        .onChange(of: showOnboarding) { newValue in
            if !newValue { onboarded = true }
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:     SoundManager.shared.enterForeground()
            case .background: SoundManager.shared.enterBackground()
            default:          break
            }
        }
    }
}

// MARK: - Router root
struct RootView: View {
    @EnvironmentObject var router: AppRouter

    var body: some View {
        ZStack {
            switch router.screen {
            case .home:     HomeView()
            case .levels:   LevelsView()
            case .game:     GameView(levelId: router.currentLevel).id(router.gameToken)
            case .shop:     ShopView()
            case .upgrades: UpgradesView()
            case .trophy:   TrophyView()
            case .settings: SettingsView()
            }
        }
        .transition(.opacity)
    }
}

#Preview {
    ContentView()
}
