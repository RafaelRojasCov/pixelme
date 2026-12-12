#!/usr/bin/env python3
"""Generate code from replica/design/tokens.json. Standard library only.

    python3 replica/design/gen_tokens.py

Writes:
  Sources/PixelMeCore/Design/DesignTokens.generated.swift  the app (Swift, no AppKit)
  replica/design/tokens.css                               the website (custom properties)
  replica/design/tailwind.tokens.cjs                      the website (Tailwind theme.extend)

Never edit the generated files by hand: change tokens.json, run the contrast
check, then run this.
"""

import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TOKENS = os.path.join(ROOT, "replica", "design", "tokens.json")
SWIFT_OUT = os.path.join(ROOT, "Sources", "PixelMeCore", "Design", "DesignTokens.generated.swift")
CSS_OUT = os.path.join(ROOT, "replica", "design", "tokens.css")
TW_OUT = os.path.join(ROOT, "replica", "design", "tailwind.tokens.cjs")

HEADER = "Generated from replica/design/tokens.json by replica/design/gen_tokens.py. Do not edit."


def camel(name):
    parts = re.split(r"[-_]", name)
    return parts[0] + "".join(p[:1].upper() + p[1:] for p in parts[1:])


def swift_color(hexv):
    return "RGBA(hex: 0x%s)" % hexv.lstrip("#").upper()


def split_colors(color):
    base = {k: v for k, v in color.items() if isinstance(v, str)}
    groups = {k: v for k, v in color.items() if isinstance(v, dict)}
    return base, groups


def gen_swift(t):
    base, groups = split_colors(t["color"])
    out = ["// " + HEADER, "", "// swiftlint:disable all", "",
           "/// A colour as plain numbers, so PixelMeCore stays free of AppKit.",
           "public struct RGBA: Hashable, Codable, Sendable {",
           "    public var r: Double, g: Double, b: Double, a: Double",
           "    public init(r: Double, g: Double, b: Double, a: Double = 1) {",
           "        self.r = r; self.g = g; self.b = b; self.a = a",
           "    }",
           "    public init(hex: UInt32, alpha: Double = 1) {",
           "        self.init(r: Double((hex >> 16) & 0xFF) / 255,",
           "                  g: Double((hex >> 8) & 0xFF) / 255,",
           "                  b: Double(hex & 0xFF) / 255, a: alpha)",
           "    }",
           "    public func withAlpha(_ alpha: Double) -> RGBA { RGBA(r: r, g: g, b: b, a: alpha) }",
           "}", "",
           "public struct TypeStyle: Hashable, Sendable {",
           "    public let size: Double, lineHeight: Double, weight: Int",
           "}", "",
           "public enum DesignTokens {", "",
           "    /// UI colours, light appearance.",
           "    public enum Palette {"]
    for k, v in base.items():
        out.append("        public static let %s = %s" % (camel(k), swift_color(v)))
    out.append("    }")
    for g, vals in groups.items():
        out.append("")
        out.append("    public enum %s {" % (camel(g)[:1].upper() + camel(g)[1:]))
        for k, v in vals.items():
            out.append("        public static let %s = %s" % (camel(k), swift_color(v)))
        out.append("    }")
    out += ["", "    public enum Metrics {"]
    for k, v in t["overlay"].items():
        if isinstance(v, list):
            out.append("        public static let %s: [Double] = %s" % (camel(k), json.dumps(v)))
        else:
            out.append("        public static let %s: Double = %s" % (camel(k), v))
    out.append("    }")
    out += ["", "    public enum Radius {"]
    for k, v in t["radius"].items():
        out.append("        public static let %s: Double = %s" % (camel(k), v))
    out.append("    }")
    out += ["", "    public static let space: [Double] = %s" % json.dumps(t["space"]), "",
            "    public enum Typography {"]
    for k, v in t["type"].items():
        out.append("        public static let %s = TypeStyle(size: %s, lineHeight: %s, weight: %s)"
                   % (camel(k), v["size"], v["line"], v["weight"]))
    out.append("    }")
    out += ["", "    public enum Motion {"]
    for k, v in t["motion"].items():
        if k.startswith("_") or not v.endswith("ms"):
            continue
        out.append("        public static let %s: Double = %s  // seconds" % (camel(k), int(v[:-2]) / 1000))
    out.append("    }")
    out.append("}")
    return "\n".join(out) + "\n"


def gen_css(t):
    base, groups = split_colors(t["color"])
    lines = ["/* " + HEADER + " */", ":root {"]
    for k, v in base.items():
        lines.append("  --color-%s: %s;" % (k, v))
    for k, v in groups.get("overlay", {}).items():
        lines.append("  --color-overlay-%s: %s;" % (k, v))
    lines.append("  --font-sans: %s;" % t["font"]["sans"])
    lines.append("  --font-mono: %s;" % t["font"]["mono"])
    for k, v in t["radius"].items():
        lines.append("  --radius-%s: %spx;" % (k, v))
    for i, v in enumerate(t["space"]):
        lines.append("  --space-%d: %spx;" % (i, v))
    for k, v in t["shadow"].items():
        lines.append("  --shadow-%s: %s;" % (k, v))
    for k, v in t["motion"].items():
        if not k.startswith("_"):
            lines.append("  --motion-%s: %s;" % (k, v))
    lines.append("}")
    if "dark" in groups:
        lines.append("@media (prefers-color-scheme: dark) {")
        lines.append("  :root {")
        for k, v in groups["dark"].items():
            lines.append("    --color-%s: %s;" % (k, v))
        lines.append("  }")
        lines.append("}")
    return "\n".join(lines) + "\n"


def gen_tailwind(t):
    base, groups = split_colors(t["color"])
    colors = {k: "var(--color-%s)" % k for k in base}
    colors["overlay"] = {k: "var(--color-overlay-%s)" % k for k in groups.get("overlay", {})}
    theme = {
        "colors": colors,
        "fontFamily": {"sans": ["var(--font-sans)"], "mono": ["var(--font-mono)"]},
        "borderRadius": {k: "var(--radius-%s)" % k for k in t["radius"]},
        "boxShadow": {k: "var(--shadow-%s)" % k for k in t["shadow"]},
        "fontSize": {k: ["%spx" % v["size"], {"lineHeight": "%spx" % v["line"], "fontWeight": str(v["weight"])}]
                     for k, v in t["type"].items()},
    }
    return ("// " + HEADER + "\n// Use in tailwind.config: theme: { extend: require('./tailwind.tokens.cjs') }\n"
            "module.exports = " + json.dumps(theme, indent=2) + ";\n")


def main():
    with open(TOKENS, encoding="utf-8") as fh:
        t = json.load(fh)
    os.makedirs(os.path.dirname(SWIFT_OUT), exist_ok=True)
    for path, text in ((SWIFT_OUT, gen_swift(t)), (CSS_OUT, gen_css(t)), (TW_OUT, gen_tailwind(t))):
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
        print("wrote", os.path.relpath(path, ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
