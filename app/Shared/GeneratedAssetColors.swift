import SwiftUI
import UIKit

// 由 build-ios16/gen_colors.py 从 Assets.xcassets 生成，不要手改。
//
// 这个构建没有 actool，Assets.xcassets 编不成 Assets.car，`Color("名字")`
// 会解析成空。这里的数值与对应 .colorset 的 Contents.json 一致（浅色 + 深色），
// 深浅切换走 UIColor 的动态 provider，和资产目录里的颜色行为相同。

private extension UIColor {
    convenience init(dshRGB hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

private let dshAssetColorTable: [String: (light: UInt32, dark: UInt32?)] = [
    "AccentColor": (0x0C0C0D, 0xF2F2F3),
    "Background": (0xFFFFFF, 0x0C0C0D),
    "Bubble": (0xECECEE, 0x222225),
    "Control": (0xE5E5E8, 0x2A2A2E),
    "DiffAddBackground": (0xE6F4EE, 0x123326),
    "DiffAddText": (0x0B6A4F, 0x8EE6BC),
    "DiffDeleteBackground": (0xFDECEA, 0x3A1A17),
    "DiffDeleteText": (0x9A2A1A, 0xFFB4A8),
    "Field": (0xF3F3F4, 0x1A1A1C),
    "Grouped": (0xF5F5F6, 0x141416),
    "Ink": (0x0C0C0D, 0xF2F2F3),
    "OnInk": (0xFFFFFF, 0x0C0C0D),
    "Scrim": (0x0C0C0D, 0x000000),
    "Spot": (0xF2552C, 0xFF6B42),
    "StatusRunning": (0x12A06A, 0x3DD68C),
    "StatusWaiting": (0xD98A00, 0xF5A524),
    "Stroke": (0xE3E3E6, 0x2E2E32),
    "TextFaint": (0xA3A3AA, 0x6E6E74),
    "TextSecondary": (0x6B6B72, 0x9A9AA0),
]

extension Color {
    /// 资产目录里那个颜色的替代品（见上）。
    init(asset name: String) {
        guard let entry = dshAssetColorTable[name] else {
            assertionFailure("未知的资产颜色：\(name)")
            self = .clear
            return
        }
        guard let dark = entry.dark else {
            self.init(uiColor: UIColor(dshRGB: entry.light))
            return
        }
        let light = UIColor(dshRGB: entry.light)
        let darkColor = UIColor(dshRGB: dark)
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? darkColor : light
        })
    }
}

extension UIColor {
    /// 资产目录里那个颜色，给 UIKit 侧用（`UIColor(named:)` 的替代品）。
    static func dshAsset(_ name: String) -> UIColor? {
        guard let entry = dshAssetColorTable[name] else { return nil }
        guard let dark = entry.dark else { return UIColor(dshRGB: entry.light) }
        let light = UIColor(dshRGB: entry.light)
        let darkColor = UIColor(dshRGB: dark)
        return UIColor { traits in
            traits.userInterfaceStyle == .dark ? darkColor : light
        }
    }
}
