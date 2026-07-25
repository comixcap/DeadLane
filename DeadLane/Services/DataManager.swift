//
//  DataManager.swift
//  DeadLane
//
//  Single source of truth — coins, level progress/stars, squad skins,
//  permanent upgrades (with real gameplay effects), achievements and stats.
//  Everything persists to UserDefaults.
//

import Foundation
import Combine

@MainActor
final class DataManager: ObservableObject {

    // MARK: - Published state
    @Published private(set) var coins: Int
    @Published private(set) var levelStars: [Int: Int]      // levelId -> stars (1...3); key present == completed
    @Published private(set) var ownedSkins: Set<Int>
    @Published private(set) var equippedSkin: Int
    @Published private(set) var upgradeLevels: [Int: Int]   // upgradeId -> level (0...max)
    @Published private(set) var earnedAchievements: Set<Int>
    // Stats (drive achievements)
    @Published private(set) var totalCoinsEarned: Int
    @Published private(set) var bossesDefeated: Int
    @Published private(set) var maxSquadEver: Int

    // MARK: - Keys
    private enum K {
        static let coins  = "zr_coins"
        static let stars  = "zr_levelStars"
        static let owned  = "zr_ownedSkins"
        static let equip  = "zr_equipped"
        static let upg    = "zr_upgrades"
        static let ach    = "zr_achievements"
        static let earned = "zr_totalCoinsEarned"
        static let boss   = "zr_bossesDefeated"
        static let maxsq  = "zr_maxSquad"
        static let seeded = "zr_seeded_v1"
    }
    private let d = UserDefaults.standard

    // MARK: - Init
    init() {
        let firstRun = !d.bool(forKey: K.seeded)
        coins = firstRun ? 0 : d.integer(forKey: K.coins)
        levelStars = DataManager.decode([Int: Int].self, d.data(forKey: K.stars)) ?? [:]
        ownedSkins = Set(DataManager.decode([Int].self, d.data(forKey: K.owned)) ?? [0])
        equippedSkin = firstRun ? 0 : d.integer(forKey: K.equip)
        upgradeLevels = DataManager.decode([Int: Int].self, d.data(forKey: K.upg)) ?? [:]
        earnedAchievements = Set(DataManager.decode([Int].self, d.data(forKey: K.ach)) ?? [])
        totalCoinsEarned = d.integer(forKey: K.earned)
        bossesDefeated = d.integer(forKey: K.boss)
        maxSquadEver = d.integer(forKey: K.maxsq)
        if firstRun {
            ownedSkins = [0]
            d.set(true, forKey: K.seeded)
            saveAll()
        }
    }

    // MARK: - Levels
    func isCompleted(_ id: Int) -> Bool { levelStars[id] != nil }
    func stars(_ id: Int) -> Int { levelStars[id] ?? 0 }
    var completedCount: Int { levelStars.count }

    func isLevelUnlocked(_ id: Int) -> Bool {
        guard id >= 1, id <= GameContent.totalLevels else { return false }
        if id == 1 { return true }
        return isCompleted(id - 1)
    }

    /// Record the end of a run (win OR lose) — updates the max-squad stat.
    func recordRun(maxSquad: Int) {
        if maxSquad > maxSquadEver { maxSquadEver = maxSquad; d.set(maxSquadEver, forKey: K.maxsq) }
        checkAchievements()
    }

    /// Apply a completed (won) level. `awardedCoins` is the final amount to bank
    /// (the engine already applied the Salvage multiplier, so it isn't applied again
    /// here — keeping it in one place means the win popup matches the balance change).
    func completeLevel(id: Int, stars: Int, awardedCoins: Int) {
        let prev = levelStars[id] ?? -1
        if stars > prev { levelStars[id] = stars }
        coins += awardedCoins
        totalCoinsEarned += awardedCoins
        bossesDefeated += 1
        checkAchievements()
        saveAll()
    }

    // MARK: - Coins
    func canAfford(_ amount: Int) -> Bool { coins >= amount }
    @discardableResult
    func spend(_ amount: Int) -> Bool {
        guard coins >= amount else { return false }
        coins -= amount
        d.set(coins, forKey: K.coins)
        return true
    }

    // MARK: - Skins
    func isSkinOwned(_ id: Int) -> Bool { ownedSkins.contains(id) }
    func isSkinReleased(_ skin: SkinDef) -> Bool { skin.unlockLevel == 0 || isCompleted(skin.unlockLevel) }

    @discardableResult
    func buySkin(_ skin: SkinDef) -> Bool {
        guard !skin.isComingSoon, !isSkinOwned(skin.id), spend(skin.price) else { return false }
        ownedSkins.insert(skin.id)
        saveSkins()
        return true
    }
    func equip(_ id: Int) {
        guard isSkinOwned(id) else { return }
        equippedSkin = id
        d.set(id, forKey: K.equip)
    }
    var equippedSkinDef: SkinDef { GameContent.skin(equippedSkin) }

    // MARK: - Upgrades (levels + real effects)
    func upgradeLevel(_ id: Int) -> Int { upgradeLevels[id] ?? 0 }
    func isUpgradeMaxed(_ u: UpgradeDef) -> Bool { upgradeLevel(u.id) >= u.maxLevel }
    func nextUpgradeCost(_ u: UpgradeDef) -> Int { u.cost(forLevel: upgradeLevel(u.id)) }

    @discardableResult
    func buyUpgrade(_ u: UpgradeDef) -> Bool {
        let lvl = upgradeLevel(u.id)
        guard lvl < u.maxLevel, spend(u.cost(forLevel: lvl)) else { return false }
        upgradeLevels[u.id] = lvl + 1
        saveUpgrades()
        checkAchievements()
        return true
    }

    /// Effects (read by GameEngine) — keyed by UpgradeKind's id.
    var startSquadBonus: Int   { 3 * upgradeLevel(UpgradeKind.reinforce.rawValue) }
    var squadDamageMult: Double { 1 + 0.18 * Double(upgradeLevel(UpgradeKind.firepower.rawValue)) }
    var armorMult: Double       { max(0.40, 1 - 0.12 * Double(upgradeLevel(UpgradeKind.armor.rawValue))) }
    var coinMultiplier: Double  { 1 + 0.20 * Double(upgradeLevel(UpgradeKind.magnet.rawValue)) }
    var lateralSpeedMult: Double { 1 + 0.15 * Double(upgradeLevel(UpgradeKind.agility.rawValue)) }

    // MARK: - Achievements
    func hasAchievement(_ id: Int) -> Bool { earnedAchievements.contains(id) }

    private func checkAchievements() {
        var changed = false
        func grant(_ id: Int, _ cond: Bool) {
            if cond && !earnedAchievements.contains(id) { earnedAchievements.insert(id); changed = true }
        }
        grant(0, isCompleted(1))
        grant(1, maxSquadEver >= 100)
        grant(2, isCompleted(5))
        grant(3, isCompleted(10))
        grant(4, completedCount >= GameContent.totalLevels)
        grant(5, totalCoinsEarned >= 2000)
        grant(6, levelStars.values.contains(3))
        grant(7, bossesDefeated >= 25)
        grant(8, GameContent.upgrades.contains { upgradeLevel($0.id) >= $0.maxLevel })
        if changed { d.set(encode(Array(earnedAchievements)), forKey: K.ach) }
    }

    // MARK: - Reset
    func resetProgress() {
        coins = 0
        levelStars = [:]
        ownedSkins = [0]
        equippedSkin = 0
        upgradeLevels = [:]
        earnedAchievements = []
        totalCoinsEarned = 0
        bossesDefeated = 0
        maxSquadEver = 0
        d.set(false, forKey: "zr_onboarded")   // replay the intro on next launch
        saveAll()
    }

    // MARK: - Persistence
    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data?) -> T? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    private func encode<T: Encodable>(_ value: T) -> Data? { try? JSONEncoder().encode(value) }

    private func saveSkins() {
        d.set(encode(Array(ownedSkins)), forKey: K.owned)
        d.set(equippedSkin, forKey: K.equip)
    }
    private func saveUpgrades() { d.set(encode(upgradeLevels), forKey: K.upg) }

    private func saveAll() {
        d.set(coins, forKey: K.coins)
        d.set(encode(levelStars), forKey: K.stars)
        d.set(encode(Array(ownedSkins)), forKey: K.owned)
        d.set(equippedSkin, forKey: K.equip)
        d.set(encode(upgradeLevels), forKey: K.upg)
        d.set(encode(Array(earnedAchievements)), forKey: K.ach)
        d.set(totalCoinsEarned, forKey: K.earned)
        d.set(bossesDefeated, forKey: K.boss)
        d.set(maxSquadEver, forKey: K.maxsq)
    }
}
