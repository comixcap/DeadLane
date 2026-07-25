//
//  SoundManager.swift
//  DeadLane
//
//  Asset-free audio: short synthesized tones for SFX plus a looping tense
//  background drone (minor key) via AVAudioEngine. Fully guarded — if audio
//  can't start, the game runs silent. Music/Sound toggles are real & persisted.
//

import AVFoundation
import UIKit
import Combine

enum SFX {
    case click, move, gate, gateBad, hit, coin, win, lose, purchase, error, blocked
}

@MainActor
final class SoundManager: ObservableObject {
    static let shared = SoundManager()

    @Published var soundOn: Bool { didSet { UserDefaults.standard.set(soundOn, forKey: "zr_sound") } }
    @Published var musicOn: Bool {
        didSet {
            UserDefaults.standard.set(musicOn, forKey: "zr_music")
            musicOn ? startMusic() : stopMusic()
        }
    }

    private let engine = AVAudioEngine()
    private let sfxPlayer = AVAudioPlayerNode()
    private let musicPlayer = AVAudioPlayerNode()
    private let gunPlayer = AVAudioPlayerNode()   // looping gunfire — STATE driven, never piles up
    private var format: AVAudioFormat!
    private let sampleRate: Double = 44_100
    private var ready = false
    private var firingNow = false

    /// True inside Xcode SwiftUI Previews / canvas — audio must stay silent there.
    static var isPreview: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    private init() {
        // Lightweight only — just read the persisted settings.
        soundOn = (UserDefaults.standard.object(forKey: "zr_sound") as? Bool) ?? true
        musicOn = (UserDefaults.standard.object(forKey: "zr_music") as? Bool) ?? true
    }

    /// Call once from the root view's `.onAppear`. No-op in previews; safe to call twice.
    func start() {
        guard !Self.isPreview else { return }
        if !ready { setup() }
        if ready, musicOn { startMusic() }
    }

    func enterBackground() {
        guard ready else { return }
        firingNow = false                 // drop the gunfire loop when leaving
        engine.pause()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    func enterForeground() {
        guard ready, !Self.isPreview else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
        sfxPlayer.play()
        gunPlayer.play(); gunPlayer.volume = firingNow ? gunVol : 0
        if musicOn { musicPlayer.play() } else { musicPlayer.pause() }
    }

    // MARK: - Engine setup (deferred to start())
    private func setup() {
        format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)
        guard let format else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { /* keep going — playback may still work */ }

        engine.attach(sfxPlayer)
        engine.attach(musicPlayer)
        engine.attach(gunPlayer)
        engine.connect(sfxPlayer, to: engine.mainMixerNode, format: format)
        engine.connect(musicPlayer, to: engine.mainMixerNode, format: format)
        engine.connect(gunPlayer, to: engine.mainMixerNode, format: format)
        engine.prepare()
        do {
            try engine.start()
            sfxPlayer.play()
            musicPlayer.play()
            // gunfire loops forever; we toggle VOLUME (gapless, no scheduling churn,
            // can't pile up or leave a tail) — silent unless actually firing.
            if let buf = makeGunLoop() { gunPlayer.scheduleBuffer(buf, at: nil, options: [.loops], completionHandler: nil) }
            gunPlayer.volume = 0
            gunPlayer.play()
            ready = true
        } catch { ready = false }
    }

    private let gunVol: Float = 0.5

    /// Continuous gunfire by firing STATE — just toggles volume, so it's smooth
    /// (no gaps when firing flickers) and instantly silent on pause / level end.
    func setFiring(_ on: Bool) {
        guard ready, !Self.isPreview else { return }
        let want = on && soundOn
        if want == firingNow { return }
        firingNow = want
        gunPlayer.volume = want ? gunVol : 0
    }

    // MARK: - Public SFX
    func play(_ sfx: SFX) {
        guard soundOn, !Self.isPreview else { return }
        guard ready else { fallback(sfx); return }
        switch sfx {
        case .click:     tone([720], 0.06, 0.16, .quickDecay)
        case .move:      tone([460], 0.06, 0.14, .quickDecay)
        case .blocked:   tone([170, 140], 0.10, 0.18, .quickDecay)
        case .hit:       tone([200, 130], 0.05, 0.14, .quickDecay)
        case .coin:      sequence([(1046, 0.05), (1318, 0.07)], 0.14)
        case .gate:      sequence([(620, 0.05), (880, 0.08)], 0.16)
        case .gateBad:   sequence([(330, 0.07), (247, 0.12)], 0.18)
        case .purchase:  sequence([(620, 0.06), (820, 0.06), (1046, 0.10)], 0.16)
        case .win:       sequence([(523, 0.10), (659, 0.10), (784, 0.12), (1046, 0.24)], 0.18)
        case .lose:      sequence([(392, 0.16), (311, 0.16), (233, 0.30)], 0.18)
        case .error:     sequence([(300, 0.10), (220, 0.16)], 0.2)
        }
    }

    func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
    func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    // MARK: - Tone synthesis
    private enum Env { case quickDecay, soft }

    private func tone(_ freqs: [Double], _ dur: Double, _ vol: Float, _ env: Env) {
        guard let buf = makeBuffer(freqs: freqs, dur: dur, vol: vol, env: env) else { return }
        sfxPlayer.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
    }

    private func sequence(_ notes: [(Double, Double)], _ vol: Float) {
        let total = notes.reduce(0) { $0 + $1.1 }
        let frames = AVAudioFrameCount(total * sampleRate)
        guard frames > 0, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
        buf.frameLength = frames
        guard let chans = buf.floatChannelData else { return }
        var offset = 0
        for (freq, dur) in notes {
            let n = Int(dur * sampleRate)
            for i in 0..<n {
                let t = Double(i) / sampleRate
                let env = envelope(i, n, .quickDecay)
                let s = Float(sin(2 * .pi * freq * t)) * vol * env
                let idx = offset + i
                if idx < Int(frames) { chans[0][idx] = s; chans[1][idx] = s }
            }
            offset += n
        }
        sfxPlayer.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
    }

    private func makeBuffer(freqs: [Double], dur: Double, vol: Float, env: Env) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(dur * sampleRate)
        guard frames > 0, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buf.frameLength = frames
        guard let chans = buf.floatChannelData else { return nil }
        let n = Int(frames)
        for i in 0..<n {
            let t = Double(i) / sampleRate
            var s = 0.0
            for f in freqs { s += sin(2 * .pi * f * t) }
            s /= Double(freqs.count)
            let v = Float(s) * vol * envelope(i, n, env)
            chans[0][i] = v; chans[1][i] = v
        }
        return buf
    }

    private func envelope(_ i: Int, _ n: Int, _ env: Env) -> Float {
        let p = Float(i) / Float(max(n - 1, 1))
        switch env {
        case .quickDecay:
            let attack: Float = 0.06
            if p < attack { return p / attack }
            return powf(1 - (p - attack) / (1 - attack), 1.6)
        case .soft:
            return sinf(.pi * p)
        }
    }

    // MARK: - Background music (tense looping minor drone)
    private func startMusic() {
        guard ready, musicOn else { return }
        musicPlayer.stop()
        guard let buf = makeMusicLoop() else { return }
        musicPlayer.scheduleBuffer(buf, at: nil, options: [.loops], completionHandler: nil)
        musicPlayer.play()
    }

    private func stopMusic() { musicPlayer.stop() }

    /// A short looping gunfire rattle (quick bursts) — played/paused by setFiring.
    private func makeGunLoop() -> AVAudioPCMBuffer? {
        let tickGap = 0.075, total = 0.45
        let frames = AVAudioFrameCount(total * sampleRate)
        guard frames > 0, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buf.frameLength = frames
        guard let chans = buf.floatChannelData else { return nil }
        let n = Int(frames); let perTick = Int(tickGap * sampleRate); let burst = Int(0.03 * sampleRate)
        for i in 0..<n {
            let inTick = i % perTick
            var v: Float = 0
            if inTick < burst {
                let t = Double(inTick) / sampleRate
                let env = powf(1 - Float(inTick) / Float(burst), 1.8)
                v = (Float(sin(2 * .pi * 260 * t)) + Float(sin(2 * .pi * 1500 * t))) * 0.35 * env
            }
            chans[0][i] = v; chans[1][i] = v
        }
        return buf
    }

    /// A dark, looping survival pulse (A minor) — low bass pulse + sparse lead.
    private func makeMusicLoop() -> AVAudioPCMBuffer? {
        let beat = 0.36
        let lead: [Double] = [220, 0, 262, 0, 220, 0, 196, 0,
                              220, 0, 262, 294, 262, 0, 196, 0]
        let bass: [Double] = [110, 110, 0, 0, 98, 98, 0, 0,
                              110, 110, 0, 0, 87, 87, 0, 0]
        let total = beat * Double(lead.count)
        let frames = AVAudioFrameCount(total * sampleRate)
        guard frames > 0, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buf.frameLength = frames
        guard let chans = buf.floatChannelData else { return nil }
        let perNote = Int(beat * sampleRate)
        for step in 0..<lead.count {
            for i in 0..<perNote {
                let idx = step * perNote + i
                guard idx < Int(frames) else { break }
                let t = Double(i) / sampleRate
                let p = Float(i) / Float(perNote)
                let leadEnv = sinf(.pi * min(p * 1.1, 1)) * 0.035
                let bassEnv = (1 - p) * 0.06
                var s: Float = 0
                if lead[step] > 0 { s += Float(sin(2 * .pi * lead[step] * t)) * leadEnv }
                if bass[step] > 0 { s += Float(sin(2 * .pi * bass[step] * t)) * bassEnv }
                chans[0][idx] = s; chans[1][idx] = s
            }
        }
        return buf
    }

    // MARK: - Fallback (no engine)
    private func fallback(_ sfx: SFX) {
        let id: SystemSoundID
        switch sfx {
        case .coin, .purchase, .win, .gate: id = 1057
        case .lose, .error, .blocked, .gateBad, .hit: id = 1053
        default: id = 1104
        }
        AudioServicesPlaySystemSound(id)
    }
}
