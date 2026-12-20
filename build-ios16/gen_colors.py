#!/usr/bin/env python3
"""Turn Assets.xcassets' color sets into Swift.

The iOS 16 build has no actool (it ships with Xcode), so an Assets.car cannot be
made and `Color("Ink")` would resolve to nothing. This reads each `.colorset`'s
Contents.json - the same numbers Xcode would compile - and writes them out as
`Color(asset:)`, which the sources call instead. Dark variants become a dynamic
UIColor provider, exactly how a catalog color behaves.
"""
import json
import pathlib
import sys

root = pathlib.Path(__file__).resolve().parent.parent
assets = root / "app" / "DshIOS" / "Assets.xcassets"
out = root / "app" / "Shared" / "GeneratedAssetColors.swift"


def component(value):
    """`"0x0C"` and `"0.5"` both appear in Contents.json."""
    if isinstance(value, str):
        return int(value, 16) if value.lower().startswith("0x") else round(float(value) * 255)
    return round(float(value) * 255)


def rgb(color):
    space = color.get("color-space", "srgb")
    if space != "srgb":
        raise SystemExit("色彩空间 %s 暂不支持：%s" % (space, color))
    c = color["components"]
    return (component(c["red"]) << 16) | (component(c["green"]) << 8) | component(c["blue"])


table = {}
for colorset in sorted(assets.glob("*.colorset")):
    data = json.loads((colorset / "Contents.json").read_text())
    light = dark = None
    for entry in data.get("colors", []):
        appearances = [a.get("value") for a in entry.get("appearances", [])]
        if "dark" in appearances:
            dark = rgb(entry["color"])
        elif not appearances:
            light = rgb(entry["color"])
    if light is None:
        raise SystemExit("%s 没有默认（浅色）取值" % colorset.name)
    table[colorset.stem] = (light, dark)

lines = []
lines.append("import SwiftUI")
lines.append("import UIKit")
lines.append("")
lines.append("// 由 build-ios16/gen_colors.py 从 Assets.xcassets 生成，不要手改。")
lines.append("//")
lines.append("// 这个构建没有 actool，Assets.xcassets 编不成 Assets.car，`Color(\"名字\")`")
lines.append("// 会解析成空。这里的数值与对应 .colorset 的 Contents.json 一致（浅色 + 深色），")
lines.append("// 深浅切换走 UIColor 的动态 provider，和资产目录里的颜色行为相同。")
lines.append("")
lines.append("private extension UIColor {")
lines.append("    convenience init(dshRGB hex: UInt32) {")
lines.append("        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,")
lines.append("                  green: CGFloat((hex >> 8) & 0xFF) / 255,")
lines.append("                  blue: CGFloat(hex & 0xFF) / 255,")
lines.append("                  alpha: 1)")
lines.append("    }")
lines.append("}")
lines.append("")
lines.append("private let dshAssetColorTable: [String: (light: UInt32, dark: UInt32?)] = [")
for name, (light, dark) in table.items():
    dark_text = "0x%06X" % dark if dark is not None else "nil"
    lines.append('    "%s": (0x%06X, %s),' % (name, light, dark_text))
lines.append("]")
lines.append("")
lines.append("extension Color {")
lines.append("    /// 资产目录里那个颜色的替代品（见上）。")
lines.append("    init(asset name: String) {")
lines.append("        guard let entry = dshAssetColorTable[name] else {")
lines.append("            assertionFailure(\"未知的资产颜色：\\(name)\")")
lines.append("            self = .clear")
lines.append("            return")
lines.append("        }")
lines.append("        guard let dark = entry.dark else {")
lines.append("            self.init(uiColor: UIColor(dshRGB: entry.light))")
lines.append("            return")
lines.append("        }")
lines.append("        let light = UIColor(dshRGB: entry.light)")
lines.append("        let darkColor = UIColor(dshRGB: dark)")
lines.append("        self.init(uiColor: UIColor { traits in")
lines.append("            traits.userInterfaceStyle == .dark ? darkColor : light")
lines.append("        })")
lines.append("    }")
lines.append("}")
lines.append("")
lines.append("extension UIColor {")
lines.append("    /// 资产目录里那个颜色，给 UIKit 侧用（`UIColor(named:)` 的替代品）。")
lines.append("    static func dshAsset(_ name: String) -> UIColor? {")
lines.append("        guard let entry = dshAssetColorTable[name] else { return nil }")
lines.append("        guard let dark = entry.dark else { return UIColor(dshRGB: entry.light) }")
lines.append("        let light = UIColor(dshRGB: entry.light)")
lines.append("        let darkColor = UIColor(dshRGB: dark)")
lines.append("        return UIColor { traits in")
lines.append("            traits.userInterfaceStyle == .dark ? darkColor : light")
lines.append("        }")
lines.append("    }")
lines.append("}")
lines.append("")

out.write_text("\n".join(lines))
print("写了 %d 个颜色 -> %s" % (len(table), out))
for name, (light, dark) in table.items():
    print("  %-22s #%06X / %s" % (name, light, "#%06X" % dark if dark else "-"))
