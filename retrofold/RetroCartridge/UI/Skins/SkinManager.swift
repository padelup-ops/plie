//
//  SkinManager.swift
//  RetroCartridge
//

import SwiftUI
import UIKit

/// The surface of a console shell. Drawn by the console artwork.
enum SkinFinish: Sendable {
    /// Flat, lightly textured plastic.
    case matte
    /// Polished plastic with a strong highlight.
    case glossy
    /// See-through plastic that shows the parts inside.
    case translucent
    /// Wood-grain laminate, like an arcade cabinet.
    case woodGrain
}

struct SkinTheme: Equatable, Sendable {
    var bodyColor: Color
    var buttonColor: Color
    var accentColor: Color
    var textColor: Color
    var screenBorderColor: Color
    /// Fill color of the A / B action buttons.
    var actionButtonColor: Color
    /// Surface of the shell.
    var finish: SkinFinish

    // MARK: Screen bezel

    /// Top of the screen bezel's vertical gradient.
    var bezelTopColor: Color = Color(hex: "#2B2E35")
    /// Bottom of the screen bezel's vertical gradient.
    var bezelBottomColor: Color = Color(hex: "#17191D")
    /// The power LED while a game is running.
    var ledColor: Color = Color(hex: "#FF3B30")

    // MARK: Menus

    /// Colors for the library, cover and overlays while this skin is equipped.
    var menu: MenuTheme = .classic
}

// MARK: - Dark Mode

extension Color {
    /// Red, green, blue (0 to 1, sRGB) and opacity.
    fileprivate var parts: (r: Double, g: Double, b: Double, a: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func unit(_ v: CGFloat) -> Double { Double(min(max(v, 0), 1)) }
        return (unit(r), unit(g), unit(b), unit(a))
    }

    /// The same color, darker: each of red, green and blue times `factor` (opacity kept).
    func toned(_ factor: Double) -> Color {
        let p = parts
        return Color(.sRGB, red: p.r * factor, green: p.g * factor, blue: p.b * factor, opacity: p.a)
    }

    /// The same color mixed with white (`amount` 0 to 1).
    fileprivate func lightened(_ amount: Double) -> Color {
        let p = parts
        return Color(.sRGB, red: p.r + (1 - p.r) * amount, green: p.g + (1 - p.g) * amount,
                     blue: p.b + (1 - p.b) * amount, opacity: p.a)
    }

    /// How light the color looks, 0 (black) to 1 (white): the relative luminance of the contrast formula.
    fileprivate var luminance: Double {
        let p = parts
        func linear(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(p.r) + 0.7152 * linear(p.g) + 0.0722 * linear(p.b)
    }
}

extension SkinTheme {
    /// The skin as the library and the cover show it in Dark Mode: the same case in a darker tone. What is
    /// printed on it is lightened until it reads on that tone (a dark print on a light case would vanish).
    /// The console itself, in a game, keeps the skin's own colors.
    var dark: SkinTheme {
        var theme = self
        theme.bodyColor = bodyColor.toned(0.45)
        let ground = theme.bodyColor.luminance
        var text = textColor
        var step = 0
        while (text.luminance + 0.05) / (ground + 0.05) < 4.5 && step < 6 {
            step += 1
            text = textColor.lightened(Double(step) * 0.15)
        }
        theme.textColor = text
        theme.menu = menu.dark
        return theme
    }
}

extension MenuTheme {
    /// The panels in Dark Mode: the same screen and case, in darker tones. The accent keeps its color.
    var dark: MenuTheme {
        var theme = self
        theme.panelTop = panelTop.toned(0.6)
        theme.panelBottom = panelBottom.toned(0.6)
        if var shell {
            shell.caseTop = shell.caseTop.toned(0.5)
            shell.caseBottom = shell.caseBottom.toned(0.5)
            shell.stripes = shell.stripes.map { $0.toned(0.85) }
            theme.shell = shell
        }
        return theme
    }
}

enum SkinManager {
    static func theme(for skin: ConsoleSkinType) -> SkinTheme {
        switch skin {
        case .classicGrey:
            return .classicGrey
        case .atomicPurple:
            return .atomicPurple
        case .cyberpunkNeon:
            return .cyberpunkNeon
        case .arcadeCabinet:
            return .arcadeCabinet
        case .clearIce:
            return .clearIce
        case .crimsonCream:
            return .crimsonCream
        case .electricYellow:
            return .electricYellow
        case .goldEdition:
            return .goldEdition
        }
    }
}
