//
//  ColorPalette.swift
//  DeadLane
//
//  Zombie-apocalypse theme — grim concrete + steel, toxic-green undead,
//  olive squad, hazard amber, blood red for danger. All colours live here;
//  no raw Color.blue/.red/.white anywhere else.
//

import SwiftUI

enum ColorPalette {

    // MARK: - Brand / hero
    static let toxic        = Color(hex: "8CE63B")   // biohazard signature green
    static let toxicDeep    = Color(hex: "4F9E12")
    static let amber        = Color(hex: "F4C20D")   // hazard / coins
    static let amberDeep    = Color(hex: "C8920A")
    static let blood        = Color(hex: "D63A2F")   // danger / bad gates
    static let bloodDeep    = Color(hex: "8E1E16")
    static let bone         = Color(hex: "EAF0E2")   // light text on dark

    // MARK: - Sky / world background (smoggy apocalyptic dusk)
    static let skyTop       = Color(hex: "1B2430")   // dark slate
    static let skyMid       = Color(hex: "2C3A2E")   // murky green-grey
    static let skyBottom    = Color(hex: "3A2E22")   // dusty brown horizon
    static let water        = Color(hex: "12201E")   // infected water (sides of bridge)
    static let waterLite    = Color(hex: "1C3330")

    // MARK: - Bridge / road
    static let road         = Color(hex: "565A5F")   // concrete
    static let roadDark     = Color(hex: "33363B")
    static let roadEdge     = Color(hex: "23262B")
    static let laneLine     = Color(hex: "D9D2BE")
    static let rail         = Color(hex: "6E7378")   // steel guardrail
    static let railDark     = Color(hex: "3C4045")

    // MARK: - Squad (olive military)
    static let squadBody    = Color(hex: "6E7F3A")
    static let squadDark    = Color(hex: "47521F")
    static let squadHelmet  = Color(hex: "3E4A20")

    // MARK: - Zombie (sickly rot)
    static let zombie       = Color(hex: "7FA02C")
    static let zombieDark   = Color(hex: "566D17")
    static let zombieRot    = Color(hex: "3E5012")
    static let bossSkin     = Color(hex: "9AB23A")
    static let bossDark     = Color(hex: "5C6E1E")

    // MARK: - Gates
    static let gateGood     = Color(hex: "47C24A")   // green = beneficial
    static let gateGoodDeep = Color(hex: "2C7F2E")
    static let gateMul      = Color(hex: "37B0C9")   // cyan = multiplier
    static let gateMulDeep  = Color(hex: "1E7488")
    static let gateBad      = Color(hex: "D63A2F")   // red = harmful
    static let gateBadDeep  = Color(hex: "8E1E16")

    // MARK: - UI surfaces (dark steel panels)
    static let panelTop     = Color(hex: "2A3138")
    static let panelBot     = Color(hex: "171C21")
    static let panelBorder  = Color(hex: "4A5560")
    static let panelInner   = Color(hex: "10141A")
    static let textMuted    = Color(hex: "8A9AA0")
    static let lockGrey     = Color(hex: "9AA0A8")
    static let statusGreen  = Color(hex: "6DD61D")
    static let badge        = Color(hex: "1AB006")
    static let badgeEdge    = Color(hex: "0E4D00")

    // MARK: - Gradients
    static var skyGradient: LinearGradient {
        LinearGradient(colors: [skyTop, skyMid, skyBottom], startPoint: .top, endPoint: .bottom)
    }
    static var amberGradient: LinearGradient {
        LinearGradient(colors: [amber, amberDeep], startPoint: .top, endPoint: .bottom)
    }
    static var toxicGradient: LinearGradient {
        LinearGradient(colors: [toxic, toxicDeep], startPoint: .top, endPoint: .bottom)
    }
    static var bloodGradient: LinearGradient {
        LinearGradient(colors: [blood, bloodDeep], startPoint: .top, endPoint: .bottom)
    }
    static var panelGradient: LinearGradient {
        LinearGradient(colors: [panelTop, panelBot], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Hex init
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default: (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: Double(a) / 255)
    }
}
