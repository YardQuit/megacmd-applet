# test_glyphs.py: tests for the QuickShell widgets' Nerd Font glyphs.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for qml/Glyphs.js, which the Omarchy and QuickShell widgets share:
every state the shared core names has its badge glyph, every notice icon its
glyph, and every named icon is one Nerd Font glyph. Glyphs.js is a QML
JavaScript library; these tests load it in Node, so they are skipped where
Node is not installed.

Run from the repository root with:  python3 -m unittest discover -s tests
"""

import json
import pathlib
import shutil
import subprocess
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "core"))

from megacmd_applet import model  # noqa: E402

# Loads Glyphs.js without its ".pragma library" line and prints the badge
# glyph of each state named on standard input, the notice glyphs and the
# named icons.
RUNNER = """
const fs = require("fs");
const vm = require("vm");
const context = {};
vm.runInNewContext(fs.readFileSync(process.argv[1], "utf8").replace(/^\\.pragma library$/m, ""), context);
const kinds = JSON.parse(fs.readFileSync(0, "utf8"));
process.stdout.write(JSON.stringify({
  badges: Object.fromEntries(kinds.map((kind) => [kind, context.badgeGlyph(kind)])),
  notices: context.NOTICE,
  icons: Object.fromEntries(Object.keys(context).filter((name) => name.startsWith("ICON_"))
                                                .map((name) => [name, context[name]])),
}));
"""

# The Font Awesome glyphs of Nerd Fonts the badges show.
BADGES = {"missing": "\uf12a", "unknown": "\uf128", "error": "\uf12a", "warning": "\uf12a", "off": "\uf00d",
          "stopped": "\uf00d", "paused": "\uf04c", "syncing": "\uf021", "synced": "\uf00c"}


@unittest.skipUnless(shutil.which("node"), "Node is not installed")
class GlyphTests(unittest.TestCase):
    """The badge glyph for every state, and the named glyphs."""

    def setUp(self):
        done = subprocess.run(["node", "-e", RUNNER, str(ROOT / "qml" / "Glyphs.js")],
                              input=json.dumps(list(model.KINDS)), capture_output=True, text=True, check=True)
        self.glyphs = json.loads(done.stdout)

    def test_every_state_has_its_badge_glyph(self):
        self.assertEqual(self.glyphs["badges"], BADGES)

    def test_every_notice_icon_has_a_glyph(self):
        for icon in ("error", "off", "cloud"):
            glyph = self.glyphs["notices"].get(icon, "")
            self.assertEqual(len(glyph), 1, icon)
            self.assertGreaterEqual(ord(glyph), 0xF0000, icon)

    def test_every_named_icon_is_one_material_glyph(self):
        self.assertIn("ICON_SETTINGS", self.glyphs["icons"])
        for name, glyph in self.glyphs["icons"].items():
            self.assertEqual(len(glyph), 1, name)
            self.assertGreaterEqual(ord(glyph), 0xF0000, name)


if __name__ == "__main__":
    unittest.main()
