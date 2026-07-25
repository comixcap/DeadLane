//
//  AppRouter.swift
//  DeadLane
//
//  Lightweight game navigation (no TabView / NavigationView / CustomTabBar).
//  Only the game screens — the Loader→Onboarding gate lives above this in ContentView.
//

import SwiftUI
import Combine

@MainActor
final class AppRouter: ObservableObject {
    enum Screen: Equatable { case home, levels, game, shop, upgrades, trophy, settings }

    @Published var screen: Screen = .home
    @Published var currentLevel: Int = 1
    @Published var gameToken: Int = 0          // bump to force the game field to reload

    func go(_ s: Screen) {
        withAnimation(.easeInOut(duration: 0.30)) { screen = s }
    }

    func play(level: Int) {
        currentLevel = level
        gameToken &+= 1
        go(.game)
    }

    func replay() { gameToken &+= 1 }          // GameView is keyed on the token -> fresh run

    func nextLevel() {
        let next = min(currentLevel + 1, GameContent.totalLevels)
        play(level: next)
    }

    func home() { go(.home) }
    func toLevels() { go(.levels) }
}
