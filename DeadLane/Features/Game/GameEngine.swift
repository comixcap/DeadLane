//
//  GameEngine.swift
//  DeadLane
//
//  Continuous horde-shooter core (rebuilt to match the reference games):
//  the squad fires a constant stream of bullets; zombies are individual bodies
//  that pour in as a dense wall and RUN at the squad, dying in the kill-zone
//  just ahead of it — the ones that break through chew the squad. No blocking
//  blobs, no sudden lurches; the world scrolls smoothly while gates approach.
//  RUN & GUN: advance + gates + horde spawns + boss. LAST STAND: stationary,
//  timed wave + side pickups. DEMOLITION: shoot a column to wipe nearby zombies.
//

import SwiftUI
import Combine

// MARK: - Track event (gates / pickups / obstacles + spawn triggers)
final class LiveEvent: Identifiable {
    let id = UUID()
    let p: Double
    let kind: EventKind
    var resolved = false
    init(_ def: LevelEventDef) { p = def.p; kind = def.kind }
}

// MARK: - Floating feedback text
struct FloatText: Identifiable {
    let id = UUID()
    let text: String
    let color: Color
    let x: CGFloat
    let spawn: Double
}

@MainActor
final class GameEngine: ObservableObject {
    enum Phase: Equatable { case playing, paused, won, lost }

    static let deathDuration = 0.45
    static let squadSpan: CGFloat = 0.32        // width (road fraction) the squad's bullets cover
    static let liveCap = 56                      // max live zombie bodies on screen
    static let bulletCap = 90

    let config: LevelConfig
    var mode: LevelMode { config.mode }

    @Published private(set) var phase: Phase = .playing
    @Published private(set) var events: [LiveEvent]
    @Published private(set) var floats: [FloatText] = []
    @Published private(set) var zombies: [Swarmer] = []
    @Published private(set) var pickups: [DriftPickup] = []
    @Published private(set) var bullets: [Bullet] = []

    @Published private(set) var squadF: Double
    @Published private(set) var distance: Double = 0
    @Published var squadX: CGFloat = 0.5
    var targetX: CGFloat = 0.5

    // horde feed
    private var reserve = 0                      // zombie bodies waiting to enter
    private var spawnAccum = 0.0
    private var bulletAccum = 0.0
    private var pickupAccum = 0.0
    private var swarmBossSpawned = false
    private var bossAlive = false
    private var bossDeadAt: Double? = nil

    // per-level combat params (set in configure)
    private var unitHP = 8.0
    private var zSpeed = 0.22
    private var contactDmg = 1
    private var bossDPS = 6.0

    private(set) var gameTime: Double = 0
    private(set) var firing = false
    private(set) var runMaxSquad: Int
    private(set) var coinsCollected = 0

    // upgrades
    private var dmgMult = 1.0
    private var armorMult = 1.0
    private var lateralMult = 1.0
    private var coinMult = 1.0
    private var ammoUntil = 0.0
    private var ready = false

    private var loop: Timer?
    private var lastTick: Date?

    private(set) var resultStars = 0
    private(set) var resultCoins = 0
    private let bossP: Double

    init(levelId: Int) {
        let cfg = GameContent.config(levelId)
        config = cfg
        squadF = Double(cfg.startSquad)
        runMaxSquad = cfg.startSquad
        events = cfg.events.map { LiveEvent($0) }
        bossP = cfg.events.last(where: { if case .boss = $0.kind { return true }; return false })?.p ?? cfg.trackLength
    }

    // MARK: - Derived
    var squad: Int { max(0, Int(squadF.rounded())) }
    var ammoActive: Bool { gameTime < ammoUntil }
    /// Bodies still to fight (live + reserve + boss) — shown as the threat count.
    var threatCount: Int {
        let live = zombies.filter { $0.dyingSince == nil && !$0.boss && !$0.column }.count
        return live + reserve
    }
    var progress: Double {
        if mode == .swarm { return min(1, gameTime / (config.swarm?.duration ?? 1)) }
        return min(1, distance / max(1, bossP))
    }
    /// True while the boss has reached the squad and is striking it.
    var bossAtLine: Bool { zombies.contains { $0.boss && $0.dyingSince == nil && $0.y >= 0.88 } }

    // MARK: - Lifecycle
    func configure(with data: DataManager) {
        guard !ready else { return }
        squadF = Double(config.startSquad + data.startSquadBonus)
        runMaxSquad = squad
        dmgMult = data.squadDamageMult
        armorMult = data.armorMult
        lateralMult = data.lateralSpeedMult
        coinMult = data.coinMultiplier
        let t = Double(config.id - 1) / Double(GameContent.totalLevels - 1)
        unitHP = 3 + t * 12                        // pops in a hit or two early; tankier late
        contactDmg = max(1, Int((unitHP * 0.25).rounded()))
        bossDPS = Double(contactDmg) * 4
        if let sw = config.swarm { zSpeed = sw.zombieSpeed; unitHP = sw.zombieHP }
        else { zSpeed = 0.32 + t * 0.16 }          // they run at the squad (with time to mow them)
        ready = true
        startLoop()
    }

    func pause() { if phase == .playing { phase = .paused; lastTick = nil; SoundManager.shared.setFiring(false) } }
    func resume() { if phase == .paused { phase = .playing; lastTick = nil } }

    private func startLoop() {
        loop?.invalidate(); lastTick = Date()
        loop = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.tick() }
        }
    }
    private func tick() {
        let now = Date()
        let dt = lastTick.map { now.timeIntervalSince($0) } ?? (1.0 / 60.0)
        lastTick = now
        update(dt)
    }
    func stop() { loop?.invalidate(); loop = nil; SoundManager.shared.setFiring(false) }
    deinit { loop?.invalidate() }

    // MARK: - Frame update
    func update(_ rawDt: Double) {
        guard ready, phase == .playing else { return }
        let dt = min(rawDt, 0.05)
        gameTime += dt

        let lerp = min(1, dt * 9 * lateralMult)
        squadX += (targetX - squadX) * lerp
        squadX = min(0.9, max(0.1, squadX))

        if mode == .swarm { feedSwarm(dt) } else { feedTrack(dt) }
        stepCombat(dt)

        if let t = bossDeadAt, gameTime - t >= Self.deathDuration, phase == .playing { win(); return }
        if squad <= 0 && phase == .playing && bossDeadAt == nil { lose(); return }

        floats.removeAll { gameTime - $0.spawn > 0.9 }
        if squad > runMaxSquad { runMaxSquad = squad }
    }

    // MARK: - Track feed (RUN & GUN / DEMOLITION): smooth scroll + apply events
    private func feedTrack(_ dt: Double) {
        distance += config.scrollSpeed * dt
        for e in events where !e.resolved && e.p <= distance {
            e.resolved = true
            apply(e)
        }
    }

    private func apply(_ e: LiveEvent) {
        switch e.kind {
        case .gatePair(let left, let right):
            let op = squadX < 0.5 ? left : right
            squadF = Double(op.apply(squad, max: Balance.maxSquad))
            addFloat(op.text, op.isGood ? (op.isMultiplier ? ColorPalette.gateMul : ColorPalette.gateGood) : ColorPalette.gateBad, x: squadX)
            SoundManager.shared.play(op.isGood ? .gate : .gateBad)
            SoundManager.shared.haptic(op.isGood ? .light : .medium)
        case .coins(let amount, _):
            coinsCollected += amount
            addFloat("+\(fmt(amount))", ColorPalette.amber, x: squadX)
            SoundManager.shared.play(.coin)
        case .crate(let kind, _):
            switch kind {
            case .medkit:
                let add = max(5, Int(Double(squad) * 0.12)); squadF = Double(min(Balance.maxSquad, squad + add))
                addFloat("+\(add)", ColorPalette.gateGood, x: squadX); SoundManager.shared.play(.gate)
            case .ammo:
                ammoUntil = gameTime + 6; addFloat("AMMO!", ColorPalette.amber, x: squadX); SoundManager.shared.play(.purchase)
            }
            SoundManager.shared.haptic(.light)
        case .obstacle(let side, let penalty):
            let onSide = (side == .left && squadX < 0.5) || (side == .right && squadX >= 0.5)
            if onSide {
                squadF = Double(max(0, squad - penalty)); addFloat("-\(penalty)", ColorPalette.gateBad, x: squadX)
                SoundManager.shared.play(.hit); SoundManager.shared.haptic(.heavy)
            }
        case .horde(let count):
            reserve += count                              // feed the wall
        case .boss(let hp, _):
            spawnBoss(hp: hp)
        case .column(let hp, _):
            spawnColumn(hp: hp)
        }
    }

    // MARK: - Swarm feed (LAST STAND): timed wave into the reserve + side pickups
    private func feedSwarm(_ dt: Double) {
        guard let cfg = config.swarm else { return }
        let prog = min(1, gameTime / cfg.duration)
        if !swarmBossSpawned {
            // keep a FULL advancing wall — top the reserve up to a ramping target
            let liveCount = zombies.reduce(0) { $0 + (($1.dyingSince == nil && !$1.boss) ? 1 : 0) }
            let target = Int(12 + prog * 30)              // 12 -> 42 bodies present
            if reserve + liveCount < target { reserve += target - (reserve + liveCount) }
            pickupAccum += dt
            if pickupAccum >= 1.3 { pickupAccum = 0; spawnPickup() }
            if gameTime >= cfg.duration { swarmBossSpawned = true; spawnBoss(hp: cfg.bossHP) }
        }
        // collect side pickups
        for i in pickups.indices { pickups[i].y += CGFloat(0.34 * dt) }
        pickups.removeAll { pk in
            if pk.y >= 0.78 && pk.y <= 1.06 && abs(pk.x - squadX) < 0.14 { collectPickup(pk); return true }
            return pk.y > 1.15
        }
    }

    // MARK: - Shared combat (spawn wall, run, fire, melee, deaths, bullets)
    private func stepCombat(_ dt: Double) {
        // 1) pour the reserve onto the road up to the live cap
        let liveCount = zombies.reduce(0) { $0 + (($1.dyingSince == nil && !$1.boss && !$1.column) ? 1 : 0) }
        spawnAccum += dt
        var live = liveCount
        while spawnAccum >= 0.05, reserve > 0, live < Self.liveCap {
            spawnAccum -= 0.05
            spawnZombie()
            reserve -= 1; live += 1
        }

        // 2) move zombies; bosses hold at the line and melee; bodies that reach the line chew the squad
        for i in zombies.indices {
            guard zombies[i].dyingSince == nil else { continue }
            if zombies[i].column { continue }
            if zombies[i].boss {
                if zombies[i].y < 0.9 { zombies[i].y += CGFloat(zSpeed * 0.5 * dt) }
                else { squadF = max(0, squadF - bossDPS * armorMult * dt) }     // boss melee at the line
            } else {
                zombies[i].y += CGFloat(zSpeed * dt)
                if zombies[i].y >= 1.0 {
                    squadF = max(0, squadF - Double(contactDmg) * armorMult)     // breakthrough melee
                    zombies[i].dyingSince = gameTime
                    SoundManager.shared.haptic(.rigid)
                }
            }
        }

        // 3) continuous fire — full squad DPS spent FRONT-FIRST (overkill carries to
        //    the next zombie, so no damage is wasted). Only the front block that is
        //    actually hit flashes/dies → the crowd melts from the front, one rank at a time.
        // 3) FIRE — a hail of bullets straight up from the SQUAD's lane (no auto-aim).
        //    A bullet damages only a zombie it physically passes through; zombies
        //    outside the squad's column stream past untouched and reach the line.
        let liveOnRoad = zombies.contains { $0.dyingSince == nil && !$0.column }
        firing = liveOnRoad && squad > 0
        if firing {
            let dps = squadF * Balance.perSoldierDPS * dmgMult * (ammoActive ? 1.8 : 1.0)
            let fireRate = min(40.0, 8 + Double(squad) / 4)
            let perBullet = dps / fireRate
            bulletAccum += dt
            let interval = 1.0 / fireRate
            var r = SeededRNG(seed: UInt64(gameTime * 1000) &+ 17)
            while bulletAccum >= interval {
                bulletAccum -= interval
                let bx = squadX + CGFloat(r.double() - 0.5) * Self.squadSpan   // from the soldiers' columns
                bullets.append(Bullet(x: min(0.96, max(0.04, bx)), y: 0.92, vy: -2.7, dmg: perBullet))
            }
            if bullets.count > Self.bulletCap { bullets.removeFirst(bullets.count - Self.bulletCap) }
        }
        SoundManager.shared.setFiring(firing)     // continuous gunfire (volume-toggled)

        // 4) move bullets, resolve collisions (straight-line), cull
        let hitW: CGFloat = 0.05, hitDY: CGFloat = 0.06
        var kept: [Bullet] = []; kept.reserveCapacity(bullets.count)
        for var b in bullets {
            b.y += b.vy * CGFloat(dt)
            if b.y < -0.05 { continue }                          // missed — flew off the top
            var hit = false
            for zi in zombies.indices where zombies[zi].dyingSince == nil && !zombies[zi].column {
                if abs(zombies[zi].x - b.x) < hitW && abs(zombies[zi].y - b.y) < hitDY {
                    zombies[zi].hp -= b.dmg
                    zombies[zi].lastHit = gameTime
                    if zombies[zi].hp <= 0 { killZombie(zi) }
                    hit = true; break
                }
            }
            if !hit { kept.append(b) }
        }
        bullets = kept

        // 5) clear finished corpses
        zombies.removeAll { ($0.dyingSince.map { gameTime - $0 > Self.deathDuration } ?? false) }
    }

    private func killZombie(_ i: Int) {
        zombies[i].dyingSince = gameTime
        if zombies[i].boss { bossAlive = false; bossDeadAt = gameTime; SoundManager.shared.play(.win); SoundManager.shared.haptic(.heavy); return }
        if zombies[i].column { collapseColumn(at: i); return }
        coinsCollected += 1
    }

    private func spawnZombie() {
        var r = SeededRNG(seed: UInt64(gameTime * 1000) &+ UInt64(zombies.count) &+ 13)
        // centre-biased (triangular) so a positioned squad covers the bulk, while
        // some stream down the flanks and slip past to reach the line.
        let x = 0.5 + ((r.double() + r.double()) / 2 - 0.5) * 0.78
        zombies.append(Swarmer(x: CGFloat(x),
                               y: CGFloat(-0.05 - r.double() * 0.3),     // staggered entry
                               hp: unitHP, maxHP: unitHP, boss: false, phase: r.double() * 6.28))
    }
    private func spawnBoss(hp: Int) {
        bossAlive = true
        let bh = Double(hp) * unitHP * 0.8          // boss a bit easier than before, per feedback
        zombies.append(Swarmer(x: 0.5, y: -0.15, hp: bh, maxHP: bh, boss: true, phase: 0))
    }
    private func spawnColumn(hp: Int) {
        var z = Swarmer(x: 0.5, y: 0.5, hp: Double(hp) * unitHP, maxHP: Double(hp) * unitHP, boss: false, phase: 0)
        z.column = true
        zombies.append(z)
    }
    private func collapseColumn(at i: Int) {
        let cy = zombies[i].y
        addFloat("CRUSH!", ColorPalette.amber, x: zombies[i].x)
        for j in zombies.indices where zombies[j].dyingSince == nil && !zombies[j].column && !zombies[j].boss {
            if abs(zombies[j].y - cy) < 0.34 { zombies[j].dyingSince = gameTime; coinsCollected += 1 }
        }
        reserve = max(0, reserve - max(20, reserve / 2))     // crush most of the buried wall
        SoundManager.shared.play(.lose); SoundManager.shared.haptic(.heavy)
    }

    // MARK: - Swarm pickups
    private func spawnPickup() {
        var r = SeededRNG(seed: UInt64(gameTime * 1000) &+ 71)
        let roll = r.double()
        let kind: PickupKind = roll < 0.52 ? .recruit : (roll < 0.74 ? .ammo : (roll < 0.88 ? .medic : .coins))
        let amt = kind == .coins ? r.int(10...25) : (kind == .recruit ? max(6, Int(Double(squad) * 0.16)) : 0)
        pickups.append(DriftPickup(x: CGFloat(0.12 + r.double() * 0.30), y: -0.05, kind: kind, amount: amt))
    }
    private func collectPickup(_ pk: DriftPickup) {
        switch pk.kind {
        case .recruit:
            squadF = Double(min(Balance.maxSquad, squad + pk.amount)); addFloat("+\(pk.amount)", ColorPalette.gateGood, x: pk.x); SoundManager.shared.play(.gate)
        case .medic:
            let add = max(6, Int(Double(squad) * 0.15)); squadF = Double(min(Balance.maxSquad, squad + add)); addFloat("+\(add)", ColorPalette.gateGood, x: pk.x); SoundManager.shared.play(.gate)
        case .ammo:
            ammoUntil = gameTime + 6; addFloat("AMMO!", ColorPalette.amber, x: pk.x); SoundManager.shared.play(.purchase)
        case .coins:
            coinsCollected += pk.amount; addFloat("+\(fmt(pk.amount))", ColorPalette.amber, x: pk.x); SoundManager.shared.play(.coin)
        }
        SoundManager.shared.haptic(.light)
    }

    private func addFloat(_ text: String, _ color: Color, x: CGFloat) {
        floats.append(FloatText(text: text, color: color, x: x, spawn: gameTime))
    }

    // MARK: - End states
    private func win() {
        guard phase == .playing else { return }
        stop()
        resultStars = squad >= config.starGold ? 3 : (squad >= config.starSilver ? 2 : 1)
        resultCoins = Int((Double(config.reward + coinsCollected) * coinMult).rounded())
        SoundManager.shared.play(.win); SoundManager.shared.notify(.success)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { phase = .won }
    }
    private func lose() {
        guard phase == .playing else { return }
        stop()
        SoundManager.shared.play(.lose); SoundManager.shared.notify(.error)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { phase = .lost }
    }
}
