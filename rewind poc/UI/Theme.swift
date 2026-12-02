import SwiftUI
import UIKit

enum WheelShadow { case none, soft, hard }

/// A complete look: palette, fonts, device casing and wheel styling. Injected via `\.theme`.
struct Theme {
    var background: Color
    var display: Color
    var hairline: Color
    var primary: Color
    var secondary: Color
    var track: Color
    var wheel: Color
    var wheelPressed: Color
    var accent: Color
    var selectionFill: Color
    var selectionText: Color

    var rowFont: Font
    var monoFont: Font

    var body: [Color]
    var screenBezel: Color?
    var screenCorner: CGFloat
    var selectionCorner: CGFloat

    var wheelRing: Color
    var wheelCenter: Color
    var wheelCenterPressed: Color
    var wheelLabel: Color
    var wheelLabelPressed: Color
    var wheelStroke: Color
    var wheelShadow: WheelShadow

    var splashBackground: Color
    var splashText: Color
    var splashDot: Color

    var colorScheme: ColorScheme?

    static func of(_ id: ThemeID) -> Theme {
        switch id {
        case .minimal: .minimal
        case .pearl: .pearl
        case .graphite: .graphite
        case .lcd: .lcd
        case .arcade: .arcade
        }
    }

    static let minimal: Theme = {
        let background = dynamic(light: 0xF4F4F2, dark: 0x0C0C0C)
        let display = dynamic(light: 0xFFFFFF, dark: 0x161616)
        let hairline = dynamic(light: 0xDCDCD8, dark: 0x2C2C2C)
        let primary = dynamic(light: 0x141414, dark: 0xECECEC)
        let secondary = dynamic(light: 0x8A8A86, dark: 0x8A8A8A)
        let wheel = dynamic(light: 0xE8E8E5, dark: 0x1C1C1C)
        let wheelPressed = dynamic(light: 0xDDDDDA, dark: 0x252525)
        return Theme(
            background: background, display: display, hairline: hairline, primary: primary,
            secondary: secondary, track: dynamic(light: 0xE6E6E3, dark: 0x2A2A2A),
            wheel: wheel, wheelPressed: wheelPressed,
            accent: dynamic(light: 0x4C6FA8, dark: 0x86A6D8),
            selectionFill: primary, selectionText: display,
            rowFont: .system(size: 17, weight: .regular),
            monoFont: .system(size: 12, weight: .regular, design: .monospaced),
            body: [background], screenBezel: nil, screenCorner: 0,
            selectionCorner: 8,
            wheelRing: wheel, wheelCenter: background, wheelCenterPressed: wheelPressed,
            wheelLabel: secondary, wheelLabelPressed: primary, wheelStroke: hairline,
            wheelShadow: .none,
            splashBackground: background, splashText: primary, splashDot: dynamic(light: 0x4C6FA8, dark: 0x86A6D8),
            colorScheme: nil)
    }()

    static let pearl = device(
        body: [0xF7F7F5, 0xE4E4E0], bezel: 0x2B2D30, screen: 0xDDE3E8, text: 0x1C232B,
        secondary: 0x5E6B78, selection: 0x3D5A80, selectionText: 0xFFFFFF, accent: 0x3D5A80,
        track: 0xC3CCD5, ring: 0xF1F1EE, center: 0xFFFFFF, centerPressed: 0xE9E9E6,
        label: 0x9A9A96, labelPressed: 0x4A4A48, stroke: 0xD6D6D2,
        rowFont: .system(size: 16, weight: .semibold), corner: 10, scheme: .light)

    static let graphite = device(
        body: [0x3A3C40, 0x232427], bezel: 0x0A0A0B, screen: 0x121417, text: 0xE8EAED,
        secondary: 0x7D838B, selection: 0x2F6FDB, selectionText: 0xFFFFFF, accent: 0x4C8DFF,
        track: 0x2A2E34, ring: 0x2C2E32, center: 0x3A3C40, centerPressed: 0x303236,
        label: 0xA0A4AA, labelPressed: 0xFFFFFF, stroke: 0x4A4D52,
        rowFont: .system(size: 16, weight: .medium), corner: 10, scheme: .dark)

    static let lcd = device(
        body: [0x5B6152, 0x43483C], bezel: 0x1E211A, screen: 0xB7C9A0, text: 0x1F2A14,
        secondary: 0x4E5C3E, selection: 0x1F2A14, selectionText: 0xB7C9A0, accent: 0x1F2A14,
        track: 0x9DB083, ring: 0x353A2E, center: 0x2A2E24, centerPressed: 0x23271D,
        label: 0x9DAA88, labelPressed: 0xDDE8CC, stroke: 0x4C5242,
        rowFont: .system(size: 15, weight: .medium, design: .monospaced), corner: 4, scheme: .light,
        selectionCorner: 0, splashDot: 0xB7C9A0)

    static let arcade = device(
        body: [0xFFD400, 0xF5C400], bezel: 0x111111, screen: 0x111111, text: 0xFFD400,
        secondary: 0x9C8A2E, selection: 0xFFD400, selectionText: 0x111111, accent: 0xFFD400,
        track: 0x3A3418, ring: 0x1C1C1C, center: 0xFFD400, centerPressed: 0xE0BA00,
        label: 0xFFD400, labelPressed: 0xFFFFFF, stroke: 0x000000,
        rowFont: .system(size: 15, weight: .heavy, design: .monospaced), corner: 0, scheme: .light,
        selectionCorner: 0, monoWeight: .bold, wheelShadow: .hard,
        splashText: 0x111111, splashDot: 0x111111)

    private static func device(
        body: [UInt32], bezel: UInt32, screen: UInt32, text: UInt32, secondary: UInt32,
        selection: UInt32, selectionText: UInt32, accent: UInt32, track: UInt32,
        ring: UInt32, center: UInt32, centerPressed: UInt32, label: UInt32, labelPressed: UInt32,
        stroke: UInt32, rowFont: Font, corner: CGFloat, scheme: ColorScheme,
        selectionCorner: CGFloat = 2, monoWeight: Font.Weight = .regular,
        wheelShadow: WheelShadow = .soft, splashText: UInt32? = nil, splashDot: UInt32? = nil
    ) -> Theme {
        Theme(
            background: Color(hex: screen), display: Color(hex: screen), hairline: Color(hex: stroke),
            primary: Color(hex: text), secondary: Color(hex: secondary), track: Color(hex: track),
            wheel: Color(hex: ring), wheelPressed: Color(hex: centerPressed), accent: Color(hex: accent),
            selectionFill: Color(hex: selection), selectionText: Color(hex: selectionText),
            rowFont: rowFont,
            monoFont: .system(size: 12, weight: monoWeight, design: .monospaced),
            body: body.map(Color.init(hex:)), screenBezel: Color(hex: bezel), screenCorner: corner,
            selectionCorner: selectionCorner,
            wheelRing: Color(hex: ring), wheelCenter: Color(hex: center),
            wheelCenterPressed: Color(hex: centerPressed), wheelLabel: Color(hex: label),
            wheelLabelPressed: Color(hex: labelPressed), wheelStroke: Color(hex: stroke),
            wheelShadow: wheelShadow,
            splashBackground: Color(hex: body[0]), splashText: Color(hex: splashText ?? labelPressed),
            splashDot: Color(hex: splashDot ?? selection), colorScheme: scheme)
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension EnvironmentValues {
    @Entry var theme: Theme = .minimal
}

private extension Color {
    nonisolated init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

private extension UIColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
