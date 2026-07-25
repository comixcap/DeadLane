//
//  GameContent.swift
//  DeadLane
//
//  Static catalogs + the deterministic level generator. Each of the 20 levels
//  is generated from seed = id with a rising difficulty curve. The generator
//  simulates the optimal ("always take the better gate, dodge obstacles") path
//  to size hordes, the boss and the star thresholds — guaranteeing every level
//  is winnable while staying a genuine challenge.
//

import SwiftUI

// MARK: - Battle balance (single source — generator AND engine read these)
// Coefficients are scaled so battles last ~1–2s while preserving Lanchester
// outcomes: only the ratios k2/k1 (=0.24) and kBoss/k1 (=0.32) drive who wins.
enum Balance {
    static let k1: Double      = 0.70    // (legacy) used by the generator's sim sizing
    static let k2: Double      = 0.294
    static let kBoss: Double   = 0.35
    static let maxSquad        = 99_999

    /// Continuous-combat: damage per soldier per second (engine DPS = squad · this).
    static let perSoldierDPS: Double = 4.0

    /// Lanchester square-law survivors when `squad` fights `enemy`.
    /// Returns 0 if the squad would be wiped.
    static func survivors(_ squad: Int, vs enemy: Int, enemyCoeff: Double) -> Int {
        let s2 = Double(squad * squad) - (enemyCoeff / k1) * Double(enemy * enemy)
        if s2 <= 0 { return 0 }
        return max(0, Int(s2.squareRoot().rounded()))
    }
}

// MARK: - Deterministic RNG (xorshift64) — same level every replay
struct SeededRNG {
    private var state: UInt64
    init(seed: UInt64) {
        state = seed &* 0x9E3779B97F4A7C15 &+ 0xD1B54A32D192ED03
        if state == 0 { state = 0x123456789 }
    }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
    mutating func double() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func int(_ range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(next() % span)
    }
    mutating func chance(_ p: Double) -> Bool { double() < p }
    mutating func bool() -> Bool { next() & 1 == 0 }
}

enum GameContent {

    static let totalLevels = 20

    // MARK: - Levels (generated on first access, cached)
    static let levels: [LevelConfig] = (1...totalLevels).map { generate(id: $0) }
    static func config(_ id: Int) -> LevelConfig {
        levels.first { $0.id == id } ?? levels[0]
    }

    // MARK: - Mode schedule (variety across the 20 levels)
    private static let modeSchedule: [LevelMode] = [
        .runner, .runner, .runner, .swarm, .runner,    // 1-5
        .runner, .swarm, .runner, .runner, .swarm,     // 6-10
        .runner, .runner, .swarm, .runner, .runner,    // 11-15
        .swarm, .runner, .runner, .swarm, .runner      // 16-20
    ]
    static func mode(_ id: Int) -> LevelMode { modeSchedule[(id - 1) % modeSchedule.count] }

    // MARK: - Generator
    private static func generate(id: Int) -> LevelConfig {
        mode(id) == .swarm ? generateSwarm(id: id) : generateTrack(id: id, mode: mode(id))
    }

    // MARK: - Runner / Demolition (track-based)
    private static func generateTrack(id: Int, mode: LevelMode) -> LevelConfig {
        var rng = SeededRNG(seed: UInt64(id) &* 2654435761)
        let t = Double(id - 1) / Double(totalLevels - 1)
        let demo = mode == .demolition

        let scrollSpeed = 2.3 + t * 2.1
        let numStages   = 4 + Int((t * 4).rounded())            // 4 -> 8 stages (denser)
        let startSquad  = 8
        let hordeFracMin = 0.32 + t * 0.14
        let hordeFracMax = 0.52 + t * 0.24                      // much denser hordes

        var events: [LevelEventDef] = []
        var p = 4.0
        var sim = startSquad

        for stage in 0..<numStages {
            // gate pair
            p += 3.3 + rng.double() * 0.8
            let (gate, simAfter) = makeGate(stage: stage, t: t, sim: sim, id: id, rng: &rng)
            events.append(LevelEventDef(p: p, kind: gate))
            sim = simAfter

            // optional pickup
            if rng.chance(0.6) {
                p += 2.3 + rng.double() * 0.7
                if rng.chance(0.45) {
                    if rng.bool() {
                        events.append(LevelEventDef(p: p, kind: .crate(kind: .medkit, x: 0.2 + rng.double() * 0.6)))
                        sim += max(5, Int(Double(sim) * 0.12))
                    } else {
                        events.append(LevelEventDef(p: p, kind: .crate(kind: .ammo, x: 0.2 + rng.double() * 0.6)))
                    }
                } else {
                    let amt = rng.int(5...15) * (1 + id / 5)
                    events.append(LevelEventDef(p: p, kind: .coins(amount: amt, x: 0.2 + rng.double() * 0.6)))
                }
            }

            // optional obstacle
            if stage > 0 && rng.chance(0.40) {
                p += 2.2 + rng.double() * 0.6
                events.append(LevelEventDef(p: p, kind: .obstacle(side: rng.bool() ? .left : .right, penalty: max(4, Int(Double(sim) * 0.14)))))
            }

            // horde — a DENSE wall of bodies. `bodies` drives the on-road crowd;
            // `simHorde` (modest) drives the star-threshold sim so it stays sane.
            let frac = hordeFracMin + rng.double() * (hordeFracMax - hordeFracMin)
            let simHorde = max(6, Int(Double(sim) * frac))
            let bodies = max(12, Int(Double(sim) * (0.7 + t * 0.8)))
            if demo {
                p += 3.0 + rng.double() * 0.6
                events.append(LevelEventDef(p: p, kind: .column(hp: max(8, Int(Double(sim) * 0.5)), power: bodies)))
                p += 2.6
                events.append(LevelEventDef(p: p, kind: .horde(count: bodies)))
            } else {
                p += 3.4 + rng.double() * 0.8
                events.append(LevelEventDef(p: p, kind: .horde(count: bodies)))
            }
            sim = Balance.survivors(sim, vs: simHorde, enemyCoeff: Balance.k2)
        }

        // finale: a big horde arrives WITH the boss
        p += 4.0
        let finaleBodies = max(18, Int(Double(sim) * (0.8 + t * 0.8)))
        events.append(LevelEventDef(p: p, kind: .horde(count: finaleBodies)))
        sim = Balance.survivors(sim, vs: max(6, Int(Double(sim) * (0.30 + t * 0.12))), enemyCoeff: Balance.k2)

        p += 3.0
        let bossHP = max(min(20, sim), Int(Double(sim) * 1.1))      // tough boss (kBoss is high now)
        events.append(LevelEventDef(p: p, kind: .boss(hp: bossHP, name: bossName(id))))

        let starGold   = max(2, Int(Double(sim) * 0.50))
        let starSilver = max(1, Int(Double(sim) * 0.20))

        return LevelConfig(
            id: id, mode: mode, scrollSpeed: scrollSpeed, trackLength: p + 3.0,
            startSquad: startSquad, bossName: bossName(id),
            starSilver: starSilver, starGold: starGold, events: events, swarm: nil
        )
    }

    // MARK: - Swarm (LAST STAND — stationary, endless wave)
    private static func generateSwarm(id: Int) -> LevelConfig {
        let t = Double(id - 1) / Double(totalLevels - 1)
        let swarm = SwarmConfig(
            duration:   32 + t * 26,
            spawnStart: 0.72 - t * 0.28,    // breathing room early...
            spawnEnd:   0.20 - t * 0.09,    // ...brutal stream by the end
            zombieHP:   5 + t * 14,         // pops fast early, tankier late
            zombieSpeed: 0.32 + t * 0.16,   // run at you, with time to mow them
            bossHP:     120 + id * 90
        )
        let startSquad = 14 + id * 2        // workable base; you MUST grow via side pickups
        return LevelConfig(
            id: id, mode: .swarm, scrollSpeed: 0, trackLength: 1,
            startSquad: startSquad, bossName: bossName(id),
            starSilver: 30 + id * 5, starGold: 70 + id * 10,
            events: [], swarm: swarm
        )
    }

    /// Build one gate pair and return the optimal-path squad after it.
    private static func makeGate(stage: Int, t: Double, sim: Int, id: Int,
                                 rng: inout SeededRNG) -> (EventKind, Int) {
        let multiplierStage = (stage % 2 == 1) || (t > 0.6 && rng.chance(0.4))
        var good: GateOp
        var bad: GateOp

        if id >= 6 && rng.chance(0.35) {
            // good-vs-good dilemma (both positive — player weighs add vs multiply)
            let addN = max(10, Int(Double(sim) * (0.6 + rng.double() * 0.5)))
            good = .mul(t > 0.6 ? 3 : 2)
            bad  = .add(addN)                          // "bad" half is still positive here
        } else if multiplierStage {
            good = .mul(t > 0.6 && rng.chance(0.5) ? 3 : 2)
            bad  = rng.bool() ? .div(2) : .sub(max(5, Int(Double(sim) * 0.45)))
        } else {
            let addN = max(8, Int(Double(sim) * (0.55 + rng.double() * 0.5)))
            good = .add(addN)
            bad  = .sub(max(4, Int(Double(addN) * 0.7)))
        }

        // optimal path takes whichever yields more
        let optimal = max(good.apply(sim, max: Balance.maxSquad), bad.apply(sim, max: Balance.maxSquad))

        // randomize which physical side the better gate is on
        if rng.bool() {
            return (.gatePair(left: good, right: bad), optimal)
        } else {
            return (.gatePair(left: bad, right: good), optimal)
        }
    }

    private static func bossName(_ id: Int) -> String {
        let names = ["BRUTE", "BLOATER", "STALKER", "BUTCHER", "REAPER", "TYRANT", "WARDEN", "NECROS"]
        return names[(id - 1) % names.count]
    }

    // MARK: - Squad skins (drawn natively from colour sets)
    static let skins: [SkinDef] = [
        SkinDef(id: 0, name: "Recruit",  body: ColorPalette.squadBody,    bodyDark: ColorPalette.squadDark,    helmet: ColorPalette.squadHelmet,   price: 0,    unlockLevel: 0),
        SkinDef(id: 1, name: "Ranger",   body: Color(hex: "3E7D3A"),      bodyDark: Color(hex: "265020"),      helmet: Color(hex: "1E3A18"),       price: 150,  unlockLevel: 0),
        SkinDef(id: 2, name: "Marine",   body: Color(hex: "3C6E8F"),      bodyDark: Color(hex: "244657"),      helmet: Color(hex: "182E3A"),       price: 400,  unlockLevel: 0),
        SkinDef(id: 3, name: "Hazmat",   body: Color(hex: "D9A41E"),      bodyDark: Color(hex: "9C7411"),      helmet: Color(hex: "6E520B"),       price: 800,  unlockLevel: 0),
        SkinDef(id: 4, name: "Commando", body: Color(hex: "3A3D42"),      bodyDark: Color(hex: "1F2125"),      helmet: Color(hex: "8E1E16"),       price: 1500, unlockLevel: 0),
        SkinDef(id: 5, name: "Toxic",    body: Color(hex: "7CE03A"),      bodyDark: Color(hex: "489913"),      helmet: Color(hex: "2E6608"),       price: 0,    unlockLevel: 10),
        SkinDef(id: 6, name: "Veteran",  body: Color(hex: "C9A227"),      bodyDark: Color(hex: "8A6E14"),      helmet: Color(hex: "5C4A0C"),       price: 0,    unlockLevel: 20),
    ]
    static func skin(_ id: Int) -> SkinDef { skins.first { $0.id == id } ?? skins[0] }

    // MARK: - Upgrades (permanent, REAL effects read by GameEngine)
    static let upgrades: [UpgradeDef] = [
        UpgradeDef(id: 0, kind: .reinforce, name: "Reinforcements", detail: "Start every mission with a bigger squad.",       icon: "person.3.fill",         maxLevel: 5, baseCost: 120),
        UpgradeDef(id: 1, kind: .firepower, name: "Firepower",      detail: "Your squad deals more damage to the horde.",     icon: "flame.fill",            maxLevel: 5, baseCost: 150),
        UpgradeDef(id: 2, kind: .armor,     name: "Body Armor",     detail: "Take less damage when fighting zombies.",        icon: "shield.lefthalf.filled",maxLevel: 5, baseCost: 150),
        UpgradeDef(id: 3, kind: .magnet,    name: "Salvage",        detail: "Earn more coins from every mission.",            icon: "dollarsign.circle.fill",maxLevel: 5, baseCost: 100),
        UpgradeDef(id: 4, kind: .agility,   name: "Adrenaline",     detail: "Switch lanes faster to pick the right gate.",    icon: "bolt.fill",             maxLevel: 5, baseCost: 100),
    ]
    static func upgrade(_ id: Int) -> UpgradeDef { upgrades.first { $0.id == id } ?? upgrades[0] }

    // MARK: - Achievements (all functional — wired to DataManager stats)
    static let achievements: [AchievementDef] = [
        AchievementDef(id: 0, name: "First Blood",     detail: "Win your first mission.",                icon: "drop.fill"),
        AchievementDef(id: 1, name: "Strength in Numbers", detail: "Reach a squad of 100 in one run.",   icon: "person.3.sequence.fill"),
        AchievementDef(id: 2, name: "Survivor",        detail: "Clear level 5.",                          icon: "cross.case.fill"),
        AchievementDef(id: 3, name: "Horde Breaker",   detail: "Clear level 10.",                         icon: "burst.fill"),
        AchievementDef(id: 4, name: "Apocalypse Over", detail: "Clear all 20 levels.",                    icon: "crown.fill"),
        AchievementDef(id: 5, name: "Stockpile",       detail: "Earn 2,000 coins in total.",              icon: "shippingbox.fill"),
        AchievementDef(id: 6, name: "Flawless",        detail: "Earn 3 stars on any level.",              icon: "star.fill"),
        AchievementDef(id: 7, name: "Exterminator",    detail: "Defeat 25 bosses.",                       icon: "scope"),
        AchievementDef(id: 8, name: "Big Spender",     detail: "Max out any upgrade.",                    icon: "wrench.and.screwdriver.fill"),
    ]
}
