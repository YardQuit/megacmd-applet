# test_qml_install.py: tests for where the QuickShell front-ends find their shared parts once installed.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for the installed Omarchy and QuickShell front-ends: make installs
them into a temporary folder, and every file a QML file imports by relative
path is there, the QuickShell applet's link reaches the core, and its qmldir
names every QML type in its folder.

Run from the repository root with:  python3 -m unittest discover -s tests
"""

import os
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
PREFIX = "/usr"
CORE = "usr/share/megacmd-applet"
APPLET = "usr/share/quickshell/bar-applets/mega"

# A QML import of a file or folder by path, with or without "as Name".
IMPORT = re.compile(r'^import\s+"([^"]+)"', re.MULTILINE)


def relative_imports(qml_file):
    """The paths QML_FILE imports by relative path, resolved from its folder."""
    return [qml_file.parent / path for path in IMPORT.findall(qml_file.read_text(encoding="utf-8"))
            if not re.match(r"^[a-z]+:", path)]


@unittest.skipUnless(shutil.which("make"), "make is not installed")
class InstalledQmlTests(unittest.TestCase):
    """The installed QML front-ends and the parts they share."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.root = pathlib.Path(cls.tmp.name)
        env = {k: v for k, v in os.environ.items() if k not in ("MAKEFLAGS", "MAKELEVEL", "MFLAGS")}
        env["HOME"] = str(cls.root / "home")
        subprocess.run(["make", "-s", "-C", str(ROOT), "install-core", "install-omarchy", "install-quickshell",
                        "DESTDIR=" + str(cls.root), "PREFIX=" + PREFIX],
                       env=env, check=True, capture_output=True, text=True)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def qml_files(self, folder):
        files = sorted((self.root / folder).glob("*.qml"))
        self.assertTrue(files, folder)
        return files

    def test_applet_link_reaches_the_installed_core(self):
        link = self.root / APPLET / "megacmd"
        self.assertTrue(link.is_symlink())
        self.assertFalse(os.path.isabs(os.readlink(link)))
        self.assertEqual(link.resolve(), (self.root / CORE).resolve())
        self.assertTrue((link / "bin" / "megacmd-applet").is_file())

    def test_core_carries_the_shared_qml_parts(self):
        for name in ("MegaService.qml", "PanelNavigator.qml", "MegaIcon.qml", "StateBadge.qml", "Glyphs.js"):
            self.assertTrue((self.root / CORE / "qml" / name).is_file(), name)

    def test_every_relative_import_of_the_quickshell_applet_is_installed(self):
        for qml in self.qml_files(APPLET):
            for path in relative_imports(qml):
                self.assertTrue(path.exists(), f"{qml.name} imports {path}")

    def test_every_relative_import_of_the_omarchy_plugin_is_installed(self):
        for qml in self.qml_files(CORE + "/omarchy"):
            for path in relative_imports(qml):
                self.assertTrue(path.exists(), f"{qml.name} imports {path}")

    def test_every_relative_import_of_the_shared_parts_is_installed(self):
        for qml in self.qml_files(CORE + "/qml"):
            for path in relative_imports(qml):
                self.assertTrue(path.exists(), f"{qml.name} imports {path}")

    def test_qmldir_names_every_type_of_the_applet(self):
        entries = {}
        for line in (self.root / APPLET / "qmldir").read_text(encoding="utf-8").splitlines():
            words = line.split()
            if words and not words[0].startswith("#"):
                entries[words[-2]] = words[-1]
        files = {qml.name for qml in self.qml_files(APPLET)}
        self.assertEqual(set(entries.values()), files)
        for name, file in entries.items():
            self.assertEqual(name + ".qml", file)
        self.assertIn("pragma Singleton", (self.root / APPLET / "MegaState.qml").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
