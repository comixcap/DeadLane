//
//  GameField.swift
//  DeadLane
//
//  The battlefield in one Canvas: a ruined highway with parallax wrecks/ruins,
//  a constant stream of bullets, and a dense wall of individual zombies that
//  run down the road and die in the kill-zone just ahead of the squad. Same
//  rendering for all three modes. 60fps, all native art.
//

import SwiftUI

struct GameField: View {
    @ObservedObject var engine: GameEngine
    let skin: SkinDef

    var body: some View {
        TimelineView(.animation) { _ in
            Canvas { ctx, size in render(&ctx, size) }
        }
    }

    // MARK: - Geometry
    private struct Geo {
        let W, H, horizonY, squadY, topW, botW, pxPerUnit: CGFloat
        func roadWidth(at y: CGFloat) -> CGFloat {
            let f = min(1, max(0, (y - horizonY) / (H - horizonY)))
            return topW + (botW - topW) * f
        }
        func depth(at y: CGFloat) -> CGFloat { min(1, max(0, (y - horizonY) / (H - horizonY))) }
        func x(_ nx: CGFloat, at y: CGFloat) -> CGFloat { W / 2 - roadWidth(at: y) / 2 + nx * roadWidth(at: y) }
    }
    private func makeGeo(_ size: CGSize) -> Geo {
        let W = size.width, H = size.height
        let botW = min(W * 0.98, 600)          // near road fills the width — camera feels low/behind
        let horizonY = H * 0.17, squadY = H * 0.83
        return Geo(W: W, H: H, horizonY: horizonY, squadY: squadY,
                   topW: botW * 0.22, botW: botW, pxPerUnit: (squadY - horizonY) / 9.0)
    }
    private func screenY(_ p: Double, _ g: Geo) -> CGFloat { g.squadY - CGFloat(p - engine.distance) * g.pxPerUnit }
    private func mapY(_ y: CGFloat, _ g: Geo) -> CGFloat { g.horizonY + y * (g.squadY - g.horizonY) }

    // MARK: - Master render
    private func render(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let g = makeGeo(size)
        let t = engine.gameTime
        drawWorld(&ctx, g)

        // track events (gates / pickups / obstacles only — hordes are entities now)
        if engine.mode != .swarm {
            var vis: [(LiveEvent, CGFloat)] = []
            for e in engine.events where !e.resolved {
                let y = screenY(e.p, g)
                if y > g.horizonY - 30 && y < g.H + 50 { vis.append((e, y)) }
            }
            vis.sort { $0.1 < $1.1 }
            for (e, y) in vis { drawTrackEvent(&ctx, e, y, g, t) }
        }
        // swarm side pickups
        for pk in engine.pickups { drawPickup(&ctx, pk, g, t) }

        drawZombies(&ctx, g, t)
        drawBullets(&ctx, g)
        drawSquad(&ctx, g, t)
        drawFloats(&ctx, g)
        fog(&ctx, g)
        threatBadge(&ctx, g)
    }

    // MARK: - World
    private func drawWorld(_ ctx: inout GraphicsContext, _ g: Geo) {
        ctx.fill(Path(CGRect(x: 0, y: 0, width: g.W, height: g.horizonY + 30)),
                 with: .linearGradient(Gradient(colors: [ColorPalette.skyTop, ColorPalette.skyMid]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.horizonY + 30)))
        let moon = CGRect(x: g.W * 0.66, y: g.horizonY * 0.18, width: g.W * 0.16, height: g.W * 0.16)
        ctx.fill(Path(ellipseIn: moon.insetBy(dx: -8, dy: -8)), with: .color(ColorPalette.blood.opacity(0.18)))
        ctx.fill(Path(ellipseIn: moon), with: .color(Color(hex: "B5443A")))
        ctx.fill(Path(ellipseIn: moon.offsetBy(dx: moon.width * 0.18, dy: -moon.height * 0.05)), with: .color(ColorPalette.skyMid.opacity(0.4)))

        ctx.fill(Path(CGRect(x: 0, y: g.horizonY, width: g.W, height: g.H - g.horizonY)),
                 with: .linearGradient(Gradient(colors: [Color(hex: "20251F"), Color(hex: "14160F")]), startPoint: CGPoint(x: 0, y: g.horizonY), endPoint: CGPoint(x: 0, y: g.H)))

        let base = Int(engine.distance)
        for k in (0...13).reversed() {
            let y = screenY(Double(base + k), g)
            guard y > g.horizonY - 10, y < g.H + 40 else { continue }
            for side in [-1.0, 1.0] as [CGFloat] {
                var r = SeededRNG(seed: UInt64(bitPattern: Int64(base + k)) &* 131 &+ (side < 0 ? 5 : 9))
                drawProp(&ctx, kind: r.int(0...3), side: side, y: y, g: g, rng: &r)
            }
        }

        var deck = Path()
        deck.move(to: CGPoint(x: g.W / 2 - g.topW / 2, y: g.horizonY)); deck.addLine(to: CGPoint(x: g.W / 2 + g.topW / 2, y: g.horizonY))
        deck.addLine(to: CGPoint(x: g.W / 2 + g.botW / 2, y: g.H)); deck.addLine(to: CGPoint(x: g.W / 2 - g.botW / 2, y: g.H)); deck.closeSubpath()
        ctx.fill(deck, with: .linearGradient(Gradient(colors: [Color(hex: "4A4E54"), Color(hex: "2C2F35")]), startPoint: CGPoint(x: 0, y: g.horizonY), endPoint: CGPoint(x: 0, y: g.H)))
        for sign in [-1.0, 1.0] {
            var curb = Path(); curb.move(to: CGPoint(x: g.W / 2 + CGFloat(sign) * g.topW / 2, y: g.horizonY)); curb.addLine(to: CGPoint(x: g.W / 2 + CGFloat(sign) * g.botW / 2, y: g.H))
            ctx.stroke(curb, with: .color(Color(hex: "1A1C20")), lineWidth: 6); ctx.stroke(curb, with: .color(ColorPalette.rail), lineWidth: 2)
        }
        for k in 0...10 {
            let y = screenY(Double(base + k), g); guard y > g.horizonY, y < g.H else { continue }
            let rw = g.roadWidth(at: y); var seam = Path(); seam.move(to: CGPoint(x: g.W / 2 - rw / 2, y: y)); seam.addLine(to: CGPoint(x: g.W / 2 + rw / 2, y: y))
            ctx.stroke(seam, with: .color(.black.opacity(0.16)), lineWidth: 1)
        }
        var dash = Path(); var cy = g.squadY; var on = true
        while cy > g.horizonY { let seg = max(4, (cy - g.horizonY) / (g.H - g.horizonY) * 26); if on { dash.move(to: CGPoint(x: g.W / 2, y: cy)); dash.addLine(to: CGPoint(x: g.W / 2, y: max(g.horizonY, cy - seg))) }; cy -= seg; on.toggle() }
        ctx.stroke(dash, with: .color(ColorPalette.laneLine.opacity(0.55)), lineWidth: 3)
    }
    private func fog(_ ctx: inout GraphicsContext, _ g: Geo) {
        ctx.fill(Path(CGRect(x: 0, y: g.horizonY - 6, width: g.W, height: g.H * 0.22)),
                 with: .linearGradient(Gradient(colors: [ColorPalette.skyMid.opacity(0.6), .clear]), startPoint: CGPoint(x: 0, y: g.horizonY - 6), endPoint: CGPoint(x: 0, y: g.horizonY + g.H * 0.16)))
    }
    private func drawProp(_ ctx: inout GraphicsContext, kind: Int, side: CGFloat, y: CGFloat, g: Geo, rng: inout SeededRNG) {
        let f = g.depth(at: y); guard f > 0.04 else { return }
        let rw = g.roadWidth(at: y); let sz = (10 + 30 * f) * (0.8 + CGFloat(rng.double()) * 0.6)
        let x = g.W / 2 + side * (rw / 2 + sz * 0.7 + 4 * f); let dark = Color(hex: "171B16")
        switch kind {
        case 0:
            let h = sz * (1.6 + CGFloat(rng.double()) * 1.4); let rect = CGRect(x: x - sz / 2, y: y - h, width: sz, height: h)
            ctx.fill(Path(rect), with: .color(dark))
            let cols = max(2, Int(sz / 9)); let rows = max(2, Int(h / 12))
            for c in 0..<cols { for rr in 0..<rows {
                let wx = rect.minX + (CGFloat(c) + 0.5) * rect.width / CGFloat(cols); let wy = rect.minY + (CGFloat(rr) + 0.6) * rect.height / CGFloat(rows)
                ctx.fill(Path(CGRect(x: wx - sz * 0.06, y: wy - sz * 0.06, width: sz * 0.12, height: sz * 0.12)), with: .color(rng.double() < 0.12 ? ColorPalette.amber.opacity(0.5) : .black.opacity(0.5)))
            } }
        case 1:
            ctx.fill(Path(CGRect(x: x - sz * 0.06, y: y - sz * 1.3, width: sz * 0.12, height: sz * 1.3)), with: .color(Color(hex: "20180F")))
            for _ in 0..<4 { let a = (rng.double() - 0.5) * 1.4; var br = Path(); br.move(to: CGPoint(x: x, y: y - sz * (0.7 + rng.double() * 0.5))); br.addLine(to: CGPoint(x: x + CGFloat(sin(a)) * sz * 0.7, y: y - sz * (1.0 + rng.double() * 0.5))); ctx.stroke(br, with: .color(Color(hex: "20180F")), lineWidth: 2.4 * f + 0.6) }
        case 2:
            let cw = sz * 1.3, ch = sz * 0.55
            ctx.fill(Path(roundedRect: CGRect(x: x - cw / 2, y: y - ch, width: cw, height: ch), cornerRadius: ch * 0.3), with: .color(Color(hex: "2A2420")))
            ctx.fill(Path(roundedRect: CGRect(x: x - cw * 0.22, y: y - ch * 1.5, width: cw * 0.5, height: ch * 0.6), cornerRadius: ch * 0.2), with: .color(Color(hex: "20242A")))
        default:
            for _ in 0..<4 { let rx = x + CGFloat(rng.double() - 0.5) * sz; let rs = sz * (0.2 + CGFloat(rng.double()) * 0.3); ctx.fill(Path(roundedRect: CGRect(x: rx - rs / 2, y: y - rs, width: rs, height: rs), cornerRadius: rs * 0.2), with: .color(dark)) }
        }
    }

    // MARK: - Track events (gates / pickups / obstacles)
    private func drawTrackEvent(_ ctx: inout GraphicsContext, _ e: LiveEvent, _ y: CGFloat, _ g: Geo, _ t: Double) {
        switch e.kind {
        case .gatePair(let l, let r): drawGate(&ctx, l, r, y, g)
        case .obstacle(let side, _):  drawObstacle(&ctx, side, y, g)
        case .coins(let amt, let x):  drawCoins(&ctx, amt, x, y, g, t)
        case .crate(let kind, let x): drawCrate(&ctx, kind, x, y, g)
        default: break   // horde/boss/column are spawned as entities
        }
    }

    private func drawGate(_ ctx: inout GraphicsContext, _ left: GateOp, _ right: GateOp, _ y: CGFloat, _ g: Geo) {
        let rw = g.roadWidth(at: y); let f = g.depth(at: y); let bandH = (26 + 30 * f); let cx = g.W / 2
        func half(_ op: GateOp, left isLeft: Bool) {
            let hx = isLeft ? cx - rw / 4 : cx + rw / 4
            let rect = CGRect(x: hx - rw / 4 + 2, y: y - bandH / 2, width: rw / 2 - 4, height: bandH)
            let c = op.isGood ? (op.isMultiplier ? ColorPalette.gateMul : ColorPalette.gateGood) : ColorPalette.gateBad
            let cd = op.isGood ? (op.isMultiplier ? ColorPalette.gateMulDeep : ColorPalette.gateGoodDeep) : ColorPalette.gateBadDeep
            ctx.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(c.opacity(0.42)))
            ctx.fill(Path(roundedRect: CGRect(x: rect.minX, y: rect.minY - 3, width: rect.width, height: 5), cornerRadius: 2.5), with: .color(c))
            ctx.stroke(Path(roundedRect: rect, cornerRadius: 6), with: .color(cd), lineWidth: 1.5)
            let fontSize = max(9, min(bandH * 0.62, (rect.width - 8) / CGFloat(max(1, op.text.count)) * 1.8))
            ctx.draw(ctx.resolve(Text(op.text).font(.system(size: fontSize, weight: .black, design: .rounded)).foregroundColor(.white)), at: CGPoint(x: hx, y: y), anchor: .center)
        }
        half(left, left: true); half(right, left: false)
    }
    private func drawObstacle(_ ctx: inout GraphicsContext, _ side: Side, _ y: CGFloat, _ g: Geo) {
        let rw = g.roadWidth(at: y); let f = g.depth(at: y); let h = 18 + 20 * f
        let cx = side == .left ? g.W / 2 - rw / 4 : g.W / 2 + rw / 4
        let rect = CGRect(x: cx - rw / 4 + 3, y: y - h / 2, width: rw / 2 - 6, height: h)
        ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(ColorPalette.roadEdge))
        var clip = ctx; clip.clip(to: Path(roundedRect: rect, cornerRadius: 4))
        let sw = h * 0.9; var sx = rect.minX - h
        while sx < rect.maxX { var st = Path(); st.move(to: CGPoint(x: sx, y: rect.minY)); st.addLine(to: CGPoint(x: sx + sw, y: rect.minY)); st.addLine(to: CGPoint(x: sx + sw - h, y: rect.maxY)); st.addLine(to: CGPoint(x: sx - h, y: rect.maxY)); st.closeSubpath(); clip.fill(st, with: .color(ColorPalette.amber)); sx += sw * 2 }
        ctx.stroke(Path(roundedRect: rect, cornerRadius: 4), with: .color(ColorPalette.amberDeep), lineWidth: 2)
    }
    private func drawCoins(_ ctx: inout GraphicsContext, _ amount: Int, _ nx: CGFloat, _ y: CGFloat, _ g: Geo, _ t: Double) {
        let f = g.depth(at: y); let s = 8 + 9 * f; let cx = g.x(nx, at: y)
        for i in -1...1 { let bob = CGFloat(sin(t * 4 + Double(i))) * 2; let r = CGRect(x: cx + CGFloat(i) * s * 1.5 - s / 2, y: y - s / 2 + bob, width: s, height: s)
            ctx.fill(Path(ellipseIn: r), with: .color(ColorPalette.amber)); ctx.stroke(Path(ellipseIn: r), with: .color(ColorPalette.amberDeep), lineWidth: 1.5) }
    }
    private func drawCrate(_ ctx: inout GraphicsContext, _ kind: CrateKind, _ nx: CGFloat, _ y: CGFloat, _ g: Geo) {
        let f = g.depth(at: y); let s = 18 + 18 * f; let cx = g.x(nx, at: y); let rect = CGRect(x: cx - s / 2, y: y - s / 2, width: s, height: s); let isMed = kind == .medkit
        ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(isMed ? ColorPalette.bone : ColorPalette.squadDark))
        ctx.stroke(Path(roundedRect: rect, cornerRadius: 4), with: .color(isMed ? ColorPalette.gateGoodDeep : ColorPalette.amberDeep), lineWidth: 2)
        if isMed { let th = s * 0.18; ctx.fill(Path(CGRect(x: cx - th / 2, y: y - s * 0.28, width: th, height: s * 0.56)), with: .color(ColorPalette.blood)); ctx.fill(Path(CGRect(x: cx - s * 0.28, y: y - th / 2, width: s * 0.56, height: th)), with: .color(ColorPalette.blood)) }
        else { ctx.draw(ctx.resolve(Text("AMMO").font(.system(size: s * 0.3, weight: .black, design: .rounded)).foregroundColor(ColorPalette.amber)), at: CGPoint(x: cx, y: y), anchor: .center) }
    }
    private func drawPickup(_ ctx: inout GraphicsContext, _ pk: DriftPickup, _ g: Geo, _ t: Double) {
        let py = mapY(pk.y, g); let f = g.depth(at: py); let px = g.x(pk.x, at: py)
        switch pk.kind {
        case .recruit:
            drawSoldier(ctx: &ctx, center: CGPoint(x: px, y: py), scale: 0.7 + f, skin: skin, phase: t * 9)
            ctx.draw(ctx.resolve(Text("+").font(.system(size: 14 + 8 * f, weight: .black, design: .rounded)).foregroundColor(ColorPalette.gateGood)), at: CGPoint(x: px, y: py - (22 + 14 * f)), anchor: .center)
        case .medic: drawCrate(&ctx, .medkit, pk.x, py, g)
        case .ammo:  drawCrate(&ctx, .ammo, pk.x, py, g)
        case .coins: drawCoins(&ctx, pk.amount, pk.x, py, g, t)
        }
    }

    // MARK: - Zombies (entities — the dense wall)
    private func drawZombies(_ ctx: inout GraphicsContext, _ g: Geo, _ t: Double) {
        let sorted = engine.zombies.sorted { $0.y < $1.y }
        for z in sorted {
            let zy = mapY(z.y, g)
            guard zy > g.horizonY - 26, zy < g.H + 40 else { continue }
            let f = max(0.05, g.depth(at: zy)); let zx = g.x(z.x, at: zy)
            if z.column { drawColumnEntity(&ctx, z, zx, zy, f, t); continue }
            // zombies a touch BIGGER than soldiers (soldier scale ≈1.35); boss huge
            let sc = z.boss ? (1.7 + 1.7 * f) : (0.7 + 1.0 * f)
            if let ds = z.dyingSince {
                // death = crumple in place (sink + fade), NO knockback / spin
                let age = t - ds
                let a = max(0, 1 - age / GameEngine.deathDuration)
                let sink = CGFloat(age) * 14 * sc
                drawZombie(&ctx, CGPoint(x: zx, y: zy + sink), scale: sc * (1 - CGFloat(age) * 0.25), alpha: a, boss: z.boss)
            } else if z.boss {
                // boss: lunge-strike at the squad when it reaches the line
                let striking = z.y >= 0.88
                let lunge = striking ? CGFloat(max(0, sin(t * 6))) * 14 * sc : 0
                drawZombie(&ctx, CGPoint(x: zx, y: zy + lunge), scale: sc, phase: t * 5 + z.phase, hitFlash: t - z.lastHit, boss: true)
                if striking && sin(t * 6) > 0.6 { drawSlash(&ctx, at: CGPoint(x: g.W / 2, y: g.squadY - 30), scale: 1.4) }
                bossBar(&ctx, hp: z.hp, maxHP: z.maxHP, name: config.bossName, at: CGPoint(x: g.W / 2, y: max(g.horizonY + 26, zy - 52 * sc)), width: g.roadWidth(at: zy) * 0.7)
            } else {
                drawZombie(&ctx, CGPoint(x: zx, y: zy), scale: sc, phase: t * 10 + z.phase, hitFlash: t - z.lastHit, boss: false)
            }
        }
    }
    private var config: LevelConfig { engine.config }

    private func drawColumnEntity(_ ctx: inout GraphicsContext, _ z: Swarmer, _ cx: CGFloat, _ y: CGFloat, _ f: CGFloat, _ t: Double) {
        let w = (18 + 26 * f); let h = (60 + 120 * f)
        if let ds = z.dyingSince {
            let age = t - ds
            var c = ctx; c.translateBy(x: cx, y: y); c.rotate(by: .radians(min(1.4, age * 4))); c.opacity = max(0, 1 - age / 0.5)
            c.fill(Path(roundedRect: CGRect(x: -w / 2, y: -h, width: w, height: h), cornerRadius: 4), with: .color(Color(hex: "8A8F96")))
            burst(&ctx, CGPoint(x: cx, y: y), age: age, scale: 1.4, color: Color(hex: "9AA0A8"), spread: 90)
            return
        }
        let rect = CGRect(x: cx - w / 2, y: y - h, width: w, height: h)
        ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .linearGradient(Gradient(colors: [Color(hex: "9AA0A8"), Color(hex: "5E636B")]), startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
        ctx.stroke(Path(roundedRect: rect, cornerRadius: 4), with: .color(Color(hex: "33363B")), lineWidth: 2)
        if z.hp / z.maxHP < 0.7 { var p = Path(); p.move(to: CGPoint(x: cx, y: y - h * 0.2)); p.addLine(to: CGPoint(x: cx - w * 0.3, y: y - h * 0.5)); p.addLine(to: CGPoint(x: cx + w * 0.2, y: y - h * 0.8)); ctx.stroke(p, with: .color(.black.opacity(0.5)), lineWidth: 2) }
        ctx.draw(ctx.resolve(Text("SHOOT").font(.system(size: max(9, 8 + 8 * f), weight: .black, design: .rounded)).foregroundColor(ColorPalette.amber)), at: CGPoint(x: cx, y: y - h - 8), anchor: .center)
    }

    private func bossBar(_ ctx: inout GraphicsContext, hp: Double, maxHP: Double, name: String, at: CGPoint, width: CGFloat) {
        let barH: CGFloat = 12; let bx = at.x - width / 2; let by = at.y
        ctx.fill(Path(roundedRect: CGRect(x: bx, y: by, width: width, height: barH), cornerRadius: 6), with: .color(ColorPalette.panelInner))
        let frac = maxHP > 0 ? CGFloat(max(0, hp / maxHP)) : 0
        ctx.fill(Path(roundedRect: CGRect(x: bx, y: by, width: width * frac, height: barH), cornerRadius: 6), with: .linearGradient(Gradient(colors: [ColorPalette.blood, ColorPalette.bloodDeep]), startPoint: CGPoint(x: bx, y: by), endPoint: CGPoint(x: bx, y: by + barH)))
        ctx.stroke(Path(roundedRect: CGRect(x: bx, y: by, width: width, height: barH), cornerRadius: 6), with: .color(ColorPalette.panelBorder), lineWidth: 1.5)
        ctx.draw(ctx.resolve(Text(name).font(.system(size: 13, weight: .black, design: .rounded)).foregroundColor(ColorPalette.bone)), at: CGPoint(x: at.x, y: by - 11), anchor: .center)
    }

    // MARK: - Bullets
    private func drawBullets(_ ctx: inout GraphicsContext, _ g: Geo) {
        for b in engine.bullets {
            let by = mapY(b.y, g); let f = g.depth(at: by); let bx = g.x(b.x, at: by)
            let len = 7 + 5 * f
            ctx.fill(Path(roundedRect: CGRect(x: bx - 1.3 * f - 0.6, y: by - len / 2, width: 2.6 * f + 1.2, height: len), cornerRadius: 1.5), with: .color(ColorPalette.amber))
        }
    }

    // MARK: - Squad (tidy depth-sorted formation — no leg-mush)
    private func drawSquad(_ ctx: inout GraphicsContext, _ g: Geo, _ t: Double) {
        let count = engine.squad; guard count > 0 else { return }
        let underAttack = engine.bossAtLine
        let shake = underAttack ? CGFloat(sin(t * 42)) * 4 : 0
        let baseX = g.x(engine.squadX, at: g.squadY) + shake
        let scale: CGFloat = 1.1
        let visible = min(20, count)
        let cols = 5
        let colSpacing = g.botW * 0.078
        let rowSpacing: CGFloat = 15 * scale
        let edge = g.botW / 2 - 14
        let minX = g.W / 2 - edge, maxX = g.W / 2 + edge
        let firing = engine.firing

        // build grid positions, then draw back-to-front for clean overlap
        var pts: [(x: CGFloat, y: CGFloat, idx: Int)] = []
        for i in 0..<visible {
            let row = i / cols, col = i % cols
            let rowCount = min(cols, visible - row * cols)
            var r = SeededRNG(seed: UInt64(i) &* 97 &+ 5)
            let jx = CGFloat(r.double() - 0.5) * colSpacing * 0.35
            let jy = CGFloat(r.double() - 0.5) * rowSpacing * 0.3
            let x = baseX + (CGFloat(col) - CGFloat(rowCount - 1) / 2) * colSpacing + jx
            let y = g.squadY - CGFloat(row) * rowSpacing + jy
            pts.append((x, y, i))
        }
        pts.sort { $0.y < $1.y }
        for p in pts {
            let px = min(maxX, max(minX, p.x))
            drawSoldier(ctx: &ctx, center: CGPoint(x: px, y: p.y), scale: scale, skin: skin, phase: t * 9 + Double(p.idx) * 0.6, firing: firing, t: t)
        }
        if underAttack && sin(t * 6) > 0.5 {
            ctx.fill(Path(ellipseIn: CGRect(x: baseX - g.botW * 0.18, y: g.squadY - 30, width: g.botW * 0.36, height: 70)),
                     with: .color(ColorPalette.blood.opacity(0.22)))
        }
        countBadge(&ctx, fmt(count), CGPoint(x: g.x(engine.squadX, at: g.squadY), y: g.squadY + 42), bg: ColorPalette.squadDark, scale: 1.15, maxW: g.W)
    }

    /// Claw-slash impact (boss strike).
    private func drawSlash(_ ctx: inout GraphicsContext, at c: CGPoint, scale: CGFloat) {
        for i in -1...1 {
            var p = Path()
            let off = CGFloat(i) * 10 * scale
            p.move(to: CGPoint(x: c.x - 22 * scale + off, y: c.y - 16 * scale))
            p.addLine(to: CGPoint(x: c.x + 22 * scale + off, y: c.y + 16 * scale))
            ctx.stroke(p, with: .color(ColorPalette.blood.opacity(0.9)), lineWidth: 3 * scale)
        }
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 26 * scale, y: c.y - 22 * scale, width: 52 * scale, height: 44 * scale)), with: .color(.white.opacity(0.12)))
    }
    // MARK: - Floats / badges
    private func drawFloats(_ ctx: inout GraphicsContext, _ g: Geo) {
        for fT in engine.floats {
            let age = engine.gameTime - fT.spawn; let alpha = max(0, 1 - age / 0.9)
            let y = g.squadY - 44 - CGFloat(age) * 95; let x = min(g.W - 70, max(70, g.x(fT.x, at: g.squadY)))
            ctx.draw(ctx.resolve(Text(fT.text).font(.system(size: 24, weight: .black, design: .rounded)).foregroundColor(fT.color.opacity(alpha))), at: CGPoint(x: x, y: y), anchor: .center)
        }
    }
    private func threatBadge(_ ctx: inout GraphicsContext, _ g: Geo) {
        let n = engine.threatCount
        guard n > 0 else { return }
        countBadge(&ctx, fmt(n), CGPoint(x: g.W / 2, y: g.horizonY + 22), bg: ColorPalette.zombieDark, scale: 1.0, maxW: g.W)
    }
    private func countBadge(_ ctx: inout GraphicsContext, _ text: String, _ at: CGPoint, bg: Color, scale: CGFloat, maxW: CGFloat) {
        let w = CGFloat(text.count) * 11 * scale + 18 * scale; let h = 22 * scale
        let cx = min(maxW - w / 2 - 6, max(w / 2 + 6, at.x)); let rect = CGRect(x: cx - w / 2, y: at.y - h / 2, width: w, height: h)
        ctx.fill(Path(roundedRect: rect, cornerRadius: h / 2), with: .color(bg.opacity(0.92)))
        ctx.stroke(Path(roundedRect: rect, cornerRadius: h / 2), with: .color(.white.opacity(0.4)), lineWidth: 1.5)
        ctx.draw(ctx.resolve(Text(text).font(.system(size: 13 * scale, weight: .black, design: .rounded)).foregroundColor(.white)), at: CGPoint(x: cx, y: at.y), anchor: .center)
    }
    private func burst(_ ctx: inout GraphicsContext, _ c: CGPoint, age: Double, scale: CGFloat, color: Color, spread: CGFloat) {
        let a = max(0, 1 - age / GameEngine.deathDuration); var rng = SeededRNG(seed: 7)
        for _ in 0..<10 { let ang = rng.double() * 2 * .pi; let dist = CGFloat(age) * spread * (0.5 + CGFloat(rng.double())); let sz = (4 + rng.double() * 7) * scale
            let px = c.x + CGFloat(cos(ang)) * dist; let py = c.y + CGFloat(sin(ang)) * dist - CGFloat(age) * 30
            ctx.fill(Path(ellipseIn: CGRect(x: px - sz / 2, y: py - sz / 2, width: sz, height: sz)), with: .color(color.opacity(a * 0.9))) }
    }
}

// MARK: - Soldier renderer (back view, facing UP — running + firing)
func drawSoldier(ctx: inout GraphicsContext, center: CGPoint, scale: CGFloat,
                 skin: SkinDef, phase: Double = 0, firing: Bool = false, t: Double = 0) {
    let s = scale
    let skinTone = Color(hex: "D8B68C"); let bootC = Color(hex: "1A1C20"); let gun = Color(hex: "23262B")
    let bob = CGFloat(sin(phase)) * 1.2 * s; let cx = center.x; let cy = center.y + bob
    let legSwing = CGFloat(sin(phase)) * 3 * s
    ctx.fill(Path(ellipseIn: CGRect(x: cx - 10 * s, y: center.y + 14 * s, width: 20 * s, height: 6 * s)), with: .color(.black.opacity(0.25)))
    for side in [-1.0, 1.0] as [CGFloat] {
        let off = side < 0 ? legSwing : -legSwing
        ctx.fill(Path(roundedRect: CGRect(x: cx + side * 3.4 * s - 1.6 * s, y: cy + 6 * s + off, width: 3.2 * s, height: 9 * s), cornerRadius: 1.6 * s), with: .color(skin.bodyDark))
        ctx.fill(Path(roundedRect: CGRect(x: cx + side * 3.4 * s - 2 * s, y: cy + 14 * s + off, width: 4 * s, height: 3 * s), cornerRadius: 1 * s), with: .color(bootC))
    }
    ctx.fill(Path(roundedRect: CGRect(x: cx - 6 * s, y: cy - 4 * s, width: 12 * s, height: 14 * s), cornerRadius: 4 * s), with: .color(Color(hex: "3A3D33")))
    ctx.fill(Path(roundedRect: CGRect(x: cx - 6.5 * s, y: cy - 3 * s, width: 13 * s, height: 15 * s), cornerRadius: 4.5 * s),
             with: .linearGradient(Gradient(colors: [skin.body, skin.bodyDark]), startPoint: CGPoint(x: cx, y: cy - 3 * s), endPoint: CGPoint(x: cx, y: cy + 12 * s)))
    for side in [-1.0, 1.0] as [CGFloat] { ctx.fill(Path(ellipseIn: CGRect(x: cx + side * 5 * s - 3 * s, y: cy - 3 * s, width: 6 * s, height: 6 * s)), with: .color(skin.body)) }
    let recoil = firing ? CGFloat(abs(sin(t * 38))) * 1.6 * s : 0; let gunTipY = cy - 17 * s + recoil
    ctx.fill(Path(roundedRect: CGRect(x: cx - 1.4 * s, y: gunTipY, width: 2.8 * s, height: 16 * s), cornerRadius: 1 * s), with: .color(gun))
    ctx.fill(Path(roundedRect: CGRect(x: cx - 2.4 * s, y: cy - 2 * s + recoil, width: 4.8 * s, height: 4 * s), cornerRadius: 1 * s), with: .color(gun))
    for side in [-1.0, 1.0] as [CGFloat] { var arm = Path(); arm.move(to: CGPoint(x: cx + side * 4.5 * s, y: cy - 1 * s)); arm.addLine(to: CGPoint(x: cx + side * 1.4 * s, y: cy - 6 * s + recoil)); ctx.stroke(arm, with: .color(skin.body), lineWidth: 3 * s) }
    ctx.fill(Path(ellipseIn: CGRect(x: cx - 2.5 * s, y: cy - 3 * s + recoil, width: 5 * s, height: 4 * s)), with: .color(skinTone))
    ctx.fill(Path(ellipseIn: CGRect(x: cx - 4 * s, y: cy - 6 * s, width: 8 * s, height: 5 * s)), with: .color(skinTone))
    ctx.fill(Path(ellipseIn: CGRect(x: cx - 5.5 * s, y: cy - 12 * s, width: 11 * s, height: 9 * s)), with: .color(skin.helmet))
    ctx.fill(Path(roundedRect: CGRect(x: cx - 6 * s, y: cy - 6.5 * s, width: 12 * s, height: 2.4 * s), cornerRadius: 1.2 * s), with: .color(skin.helmet))
    ctx.fill(Path(ellipseIn: CGRect(x: cx - 3.5 * s, y: cy - 11 * s, width: 4 * s, height: 3 * s)), with: .color(.white.opacity(0.18)))
    if firing { let fl = 0.6 + 0.5 * abs(sin(t * 40 + phase)); let r = 3.2 * s * fl
        ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: gunTipY - r, width: r * 2, height: r * 2)), with: .color(ColorPalette.amber.opacity(0.95)))
        ctx.fill(Path(ellipseIn: CGRect(x: cx - r * 0.5, y: gunTipY - r * 0.5, width: r, height: r)), with: .color(.white.opacity(0.9))) }
}

// MARK: - Zombie renderer (front view, facing DOWN — shambling, hit, death)
func drawZombie(_ ctx: inout GraphicsContext, _ center: CGPoint, scale: CGFloat,
                phase: Double = 0, hitFlash: Double = -1, topple: Double = 0, alpha: Double = 1, boss: Bool = false) {
    if topple != 0 || alpha < 1 {
        var c = ctx; c.opacity = alpha; c.translateBy(x: center.x, y: center.y); c.rotate(by: .radians(topple)); zombieBody(&c, .zero, scale, phase, hitFlash, boss)
    } else { zombieBody(&ctx, center, scale, phase, hitFlash, boss) }
}
private func zombieBody(_ ctx: inout GraphicsContext, _ origin: CGPoint, _ scale: CGFloat, _ phase: Double, _ hitFlash: Double, _ boss: Bool) {
    let s = scale
    let skin = boss ? ColorPalette.bossSkin : ColorPalette.zombie
    let skinDk = boss ? ColorPalette.bossDark : ColorPalette.zombieDark
    let shirt = boss ? Color(hex: "2E2A33") : Color(hex: "4C5747")   // torn ragged clothing
    let shirtDk = boss ? Color(hex: "1C1A20") : Color(hex: "343C30")
    let pants = Color(hex: "2C3119")
    let outline = Color.black.opacity(0.35)
    let eyeColor = boss ? ColorPalette.blood : Color(hex: "C8FF46")  // glowing
    let bob = CGFloat(sin(phase)) * 1.6 * s; let cx = origin.x; let cy = origin.y + bob
    let limpA = CGFloat(sin(phase)) * 3 * s; let limpB = CGFloat(sin(phase * 0.85 + 1)) * 2.6 * s
    let bw: CGFloat = boss ? 1.4 : 1.0

    // shadow
    ctx.fill(Path(ellipseIn: CGRect(x: origin.x - 11 * s * bw, y: origin.y + 15 * s, width: 22 * s * bw, height: 6 * s)), with: .color(.black.opacity(0.28)))

    // legs (pants) + bare feet
    for (sx, sw) in [(-4.6 * bw, limpA), (1.2 * bw, limpB)] {
        ctx.fill(Path(roundedRect: CGRect(x: cx + sx * s, y: cy + 6 * s + sw, width: 3.6 * s, height: 9 * s), cornerRadius: 1.6 * s), with: .color(pants))
        ctx.fill(Path(ellipseIn: CGRect(x: cx + sx * s - 0.4 * s, y: cy + 14 * s + sw, width: 4.4 * s, height: 3 * s)), with: .color(skinDk))
    }

    // reaching arms with clawed hands
    for side in [-1.0, 1.0] as [CGFloat] {
        let sway = CGFloat(sin(phase + (side < 0 ? 0 : 1.4))) * 1.8 * s
        let hx = cx + side * 7.5 * s * bw + sway, hy = cy + 9 * s
        var arm = Path(); arm.move(to: CGPoint(x: cx + side * 6 * s * bw, y: cy - 1 * s)); arm.addLine(to: CGPoint(x: hx, y: hy))
        ctx.stroke(arm, with: .color(skinDk), lineWidth: 3.4 * s)
        ctx.fill(Path(ellipseIn: CGRect(x: hx - 2.2 * s, y: hy - 2 * s, width: 4.4 * s, height: 4.4 * s)), with: .color(skin))
        for k in -1...1 {   // claws
            var cl = Path(); cl.move(to: CGPoint(x: hx + CGFloat(k) * 1.3 * s, y: hy + 1.5 * s)); cl.addLine(to: CGPoint(x: hx + CGFloat(k) * 1.8 * s, y: hy + 4 * s))
            ctx.stroke(cl, with: .color(Color(hex: "D9D2BE")), lineWidth: 1 * s)
        }
    }

    // torso: bare green base + torn shirt with a jagged hem
    let torso = CGRect(x: cx - 7 * s * bw, y: cy - 2 * s, width: 14 * s * bw, height: 16 * s)
    ctx.fill(Path(roundedRect: torso, cornerRadius: 5 * s),
             with: .linearGradient(Gradient(colors: [skin, skinDk]), startPoint: CGPoint(x: cx, y: cy - 2 * s), endPoint: CGPoint(x: cx, y: cy + 14 * s)))
    if boss { ctx.fill(Path(ellipseIn: CGRect(x: cx - 9.5 * s, y: cy - 7 * s, width: 13 * s, height: 11 * s)), with: .color(skinDk)) }  // hunched hump
    // torn shirt covering the upper torso (jagged hem)
    ctx.fill(Path(roundedRect: CGRect(x: torso.minX, y: torso.minY - 1 * s, width: torso.width, height: 9 * s), cornerRadius: 4 * s),
             with: .linearGradient(Gradient(colors: [shirt, shirtDk]), startPoint: CGPoint(x: cx, y: torso.minY), endPoint: CGPoint(x: cx, y: torso.minY + 9 * s)))
    var jx = torso.minX + 1 * s
    while jx < torso.maxX - 1 * s {
        ctx.fill(Path(CGRect(x: jx, y: torso.minY + 7 * s, width: 2 * s, height: 2.2 * s)), with: .color(shirtDk))
        jx += 4 * s
    }
    // exposed belly wound + ribs (boss)
    ctx.fill(Path(ellipseIn: CGRect(x: cx - 2.5 * s, y: cy + 8 * s, width: 5 * s, height: 4 * s)), with: .color(ColorPalette.bloodDeep))
    if boss { for r in 0..<3 { var rib = Path(); rib.addArc(center: CGPoint(x: cx, y: cy + CGFloat(2 + r * 3) * s), radius: 4 * s, startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false); ctx.stroke(rib, with: .color(Color(hex: "D9D2BE").opacity(0.7)), lineWidth: 1 * s) } }
    ctx.stroke(Path(roundedRect: torso, cornerRadius: 5 * s), with: .color(outline), lineWidth: 1 * s)

    // head: skull-ish with brow, sunken glowing eyes, snarling toothy mouth, jaw
    let headW = (boss ? 14 : 11.5) * s; let headR = CGRect(x: cx - headW / 2, y: cy - 14 * s, width: headW, height: headW * 1.0)
    ctx.fill(Path(ellipseIn: headR), with: .linearGradient(Gradient(colors: [skin, skinDk]), startPoint: CGPoint(x: cx, y: headR.minY), endPoint: CGPoint(x: cx, y: headR.maxY)))
    ctx.stroke(Path(ellipseIn: headR), with: .color(outline), lineWidth: 1 * s)
    ctx.fill(Path(ellipseIn: CGRect(x: cx + 1.5 * s, y: cy - 13 * s, width: 3 * s, height: 3 * s)), with: .color(ColorPalette.zombieRot))  // rot patch
    // brow
    ctx.fill(Path(roundedRect: CGRect(x: cx - 5 * s, y: cy - 11.5 * s, width: 10 * s, height: 1.8 * s), cornerRadius: 0.8 * s), with: .color(skinDk))
    // sunken eye sockets + glowing eyes
    for side in [-1.0, 1.0] as [CGFloat] {
        ctx.fill(Path(ellipseIn: CGRect(x: cx + side * 2.8 * s - 2 * s, y: cy - 11 * s, width: 3.8 * s, height: 4 * s)), with: .color(.black.opacity(0.78)))
        ctx.fill(Path(ellipseIn: CGRect(x: cx + side * 2.8 * s - 0.9 * s, y: cy - 10 * s, width: 1.9 * s, height: 1.9 * s)), with: .color(eyeColor))
    }
    // snarling mouth with teeth
    let mouth = CGRect(x: cx - 3 * s, y: cy - 6.5 * s, width: 6 * s, height: 2.8 * s)
    ctx.fill(Path(roundedRect: mouth, cornerRadius: 0.8 * s), with: .color(.black.opacity(0.7)))
    for k in 0..<3 { ctx.fill(Path(CGRect(x: mouth.minX + CGFloat(k) * 2 * s + 0.6 * s, y: mouth.minY, width: 1 * s, height: 1.4 * s)), with: .color(Color(hex: "EAF0E2"))) }

    if boss {   // shoulder spikes
        for side in [-1.0, 1.0] as [CGFloat] { var sp = Path(); sp.move(to: CGPoint(x: cx + side * 7 * s, y: cy - 1 * s)); sp.addLine(to: CGPoint(x: cx + side * 10 * s, y: cy - 6 * s)); sp.addLine(to: CGPoint(x: cx + side * 8 * s, y: cy + 1 * s)); sp.closeSubpath(); ctx.fill(sp, with: .color(skinDk)) }
    }

    if hitFlash >= 0 && hitFlash < 0.08 {
        ctx.fill(Path(ellipseIn: headR), with: .color(.white.opacity(0.6)))
        ctx.fill(Path(roundedRect: torso, cornerRadius: 5 * s), with: .color(.white.opacity(0.45)))
    }
}

// MARK: - SwiftUI soldier avatar (Shop / Home)
struct SoldierAvatar: View {
    let skin: SkinDef
    var size: CGFloat = 56
    var body: some View {
        Canvas { ctx, cv in drawSoldier(ctx: &ctx, center: CGPoint(x: cv.width / 2, y: cv.height / 2 - size * 0.04), scale: size / 30, skin: skin) }
        .frame(width: size, height: size)
    }
}
