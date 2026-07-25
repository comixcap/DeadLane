//
//  Models.swift
//  DeadLane
//
//  Core data types for the zombie lane-runner: gate operations, track events,
//  per-level config, and the meta-game catalogs (skins, upgrades, achievements).
//

import SwiftUI

// MARK: - Number formatting (1.2K, 3.4M)
func fmt(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
    if n >= 10_000    { return String(format: "%.0fK", Double(n) / 1_000) }
    if n >= 1_000     { return String(format: "%.1fK", Double(n) / 1_000) }
    return "\(n)"
}

// MARK: - Gate operation
enum GateOp: Equatable {
    case add(Int), sub(Int), mul(Int), div(Int)

    /// Apply to a squad count, clamped to [0, maxSquad].
    func apply(_ count: Int, max maxSquad: Int) -> Int {
        let result: Int
        switch self {
        case .add(let n): result = count + n
        case .sub(let n): result = count - n
        case .mul(let n): result = count * n
        case .div(let n): result = n > 0 ? count / n : count
        }
        return min(maxSquad, Swift.max(0, result))
    }

    var isGood: Bool {
        switch self { case .add, .mul: return true; case .sub, .div: return false }
    }
    var isMultiplier: Bool {
        switch self { case .mul, .div: return true; default: return false }
    }
    var text: String {
        switch self {
        case .add(let n): return "+\(fmt(n))"
        case .sub(let n): return "-\(fmt(n))"
        case .mul(let n): return "×\(n)"
        case .div(let n): return "÷\(n)"
        }
    }
}

// MARK: - Track event
enum Side { case left, right }

enum CrateKind { case medkit, ammo }   // medkit: +squad, ammo: temp damage boost

// MARK: - Level mode (the three gameplay flavours)
enum LevelMode {
    case runner        // RUN & GUN — advance, gates, hordes, boss finale
    case swarm         // LAST STAND — stationary, endless wave, grab side pickups
    case demolition    // DEMOLITION — shoot columns that collapse onto the horde

    var label: String {
        switch self { case .runner: return "RUN & GUN"; case .swarm: return "LAST STAND"; case .demolition: return "DEMOLITION" }
    }
    var icon: String {
        switch self { case .runner: return "figure.run"; case .swarm: return "shield.lefthalf.filled"; case .demolition: return "flame.fill" }
    }
}

enum EventKind {
    case gatePair(left: GateOp, right: GateOp)
    case horde(count: Int)                       // blocking — full-width zombie wave
    case boss(hp: Int, name: String)             // blocking — level finale
    case column(hp: Int, power: Int)             // blocking — shoot it down to crush the next horde
    case obstacle(side: Side, penalty: Int)      // non-blocking — barricade in one lane
    case coins(amount: Int, x: CGFloat)          // non-blocking pickup (x: 0...1 across road)
    case crate(kind: CrateKind, x: CGFloat)      // non-blocking pickup
}

/// One event placed at distance `p` along the level track.
struct LevelEventDef {
    let p: Double
    let kind: EventKind
}

// MARK: - Swarm wave parameters (LAST STAND mode)
struct SwarmConfig {
    let duration: Double           // seconds to survive before the boss appears
    let spawnStart: Double         // seconds between zombie spawns at the start
    let spawnEnd: Double           // (faster) interval at the end of the wave
    let zombieHP: Double           // hp per streaming zombie
    let zombieSpeed: Double        // normalized road-lengths per second
    let bossHP: Int
}

// MARK: - Level config
struct LevelConfig {
    let id: Int
    let mode: LevelMode
    let scrollSpeed: Double        // track-units per second (runner/demolition)
    let trackLength: Double        // total distance to the finish (runner/demolition)
    let startSquad: Int            // base squad before upgrades
    let bossName: String
    let starSilver: Int            // finish squad >= this -> 2 stars
    let starGold: Int              // finish squad >= this -> 3 stars
    let events: [LevelEventDef]    // runner/demolition track
    let swarm: SwarmConfig?        // swarm-mode parameters

    /// Coin reward for completing (before coin-magnet upgrade & in-run pickups).
    var reward: Int { 40 + id * 20 }
}

// MARK: - Swarm runtime entities (LAST STAND mode)
enum PickupKind { case recruit, ammo, medic, coins }

struct Swarmer: Identifiable {
    let id = UUID()
    var x: CGFloat          // 0...1 across the road
    var y: CGFloat          // 0 (horizon) ... 1 (squad line)
    var hp: Double
    let maxHP: Double
    let boss: Bool
    var column = false      // demolition column (stationary; AoE on death)
    var lastHit: Double = -1
    var dyingSince: Double? = nil
    let phase: Double       // animation offset
}

struct DriftPickup: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    let kind: PickupKind
    let amount: Int
}

// MARK: - Bullet (real projectile — flies straight up from the squad, no auto-aim)
struct Bullet: Identifiable {
    let id = UUID()
    var x: CGFloat          // 0...1 across the road (fixed — straight up)
    var y: CGFloat          // 1 (squad) ... 0 (horizon)
    let vy: CGFloat
    let dmg: Double         // damage dealt to whatever zombie it hits
}

// MARK: - Catalog: Squad skins (drawn natively — colour sets)
struct SkinDef: Identifiable {
    let id: Int
    let name: String
    let body: Color
    let bodyDark: Color
    let helmet: Color
    let price: Int               // 0 = free default
    let unlockLevel: Int         // >0 -> "coming soon" unlocked by clearing that level
    var isComingSoon: Bool { unlockLevel > 0 }
}

// MARK: - Catalog: Upgrades (permanent, REAL gameplay effects)
enum UpgradeKind: Int { case reinforce, firepower, armor, magnet, agility }

struct UpgradeDef: Identifiable {
    let id: Int
    let kind: UpgradeKind
    let name: String
    let detail: String
    let icon: String             // SF Symbol
    let maxLevel: Int
    let baseCost: Int            // cost of level 1; scales per level

    func cost(forLevel lvl: Int) -> Int { baseCost * (lvl + 1) }
}

// MARK: - Catalog: Achievements
struct AchievementDef: Identifiable {
    let id: Int
    let name: String
    let detail: String
    let icon: String             // SF Symbol
}
