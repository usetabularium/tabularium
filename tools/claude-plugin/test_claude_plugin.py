#!/usr/bin/env python3
"""Suite for the essence plugin in tools/claude-plugin — synthetic folders only.

    python3 tools/claude-plugin/test_claude_plugin.py

What it pins: the essence stays under SIZE_LIMIT characters, below the 10,000-character cap on a hook's
output (over it, a session gets a 2,000-character preview and most rules are lost); the shell hook prints
the essence word for word in an ordinary folder, with no python3 on its PATH too, and stays silent inside
a full Tabularium folder or one of its subfolders; an unreadable essence shows one line instead of
nothing; the manifest, hook wiring and agent are well formed. The hook runs under /bin/sh, and under dash
too where it is installed.
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
HOOK = os.path.join(HERE, "hooks", "essence.sh")
ESSENCE = os.path.join(HERE, "essence.md")
SIZE_LIMIT = 9500


SHELLS = ["/bin/sh"] + [s for s in ("/bin/dash", "/usr/bin/dash") if os.path.exists(s)][:1]


def run_hook(cwd, hook=HOOK, env=None):
    """Runs the hook in `cwd` under each shell in SHELLS; every shell must give the same result."""
    results = set()
    for sh in SHELLS:
        out = subprocess.run([sh, hook], cwd=cwd, input=json.dumps({"cwd": cwd, "source": "startup"}),
                             capture_output=True, text=True, timeout=30, env=env)
        results.add((out.returncode, out.stdout))
    assert len(results) == 1, f"shells disagree: {results}"
    return results.pop()


def contract_first_line():
    with open(os.path.join(REPO, "CLAUDE.md"), encoding="utf-8") as f:
        return f.readline().rstrip("\r\n")


class Essence(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_size_under_limit(self):
        with open(ESSENCE, encoding="utf-8") as f:
            n = len(f.read())
        self.assertLessEqual(n, SIZE_LIMIT, f"essence.md is {n} characters, over {SIZE_LIMIT}: shorten it, "
                             f"or split it across two hooks that each stand alone")

    def test_adds_essence_in_ordinary_folder(self):
        with open(ESSENCE, encoding="utf-8") as f:
            text = f.read()
        self.assertEqual(run_hook(self.tmp), (0, text))

    def test_adds_essence_without_python(self):
        bin_dir = os.path.join(self.tmp, "bin")
        os.makedirs(bin_dir)
        os.symlink(shutil.which("cat"), os.path.join(bin_dir, "cat"))
        work = os.path.join(self.tmp, "work")
        os.makedirs(work)
        with open(ESSENCE, encoding="utf-8") as f:
            text = f.read()
        self.assertEqual(run_hook(work, env={"PATH": bin_dir}), (0, text))

    def test_silent_in_full_install_and_below(self):
        with open(os.path.join(self.tmp, "CLAUDE.md"), "w", encoding="utf-8") as f:
            f.write(contract_first_line() + "\n\nrest\n")
        sub = os.path.join(self.tmp, "patients", "someone")
        os.makedirs(sub)
        for cwd in (self.tmp, sub):
            self.assertEqual(run_hook(cwd), (0, ""), cwd)
        outside = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, outside, ignore_errors=True)
        link = os.path.join(outside, "link")
        os.symlink(sub, link)
        self.assertEqual(run_hook(link, env=dict(os.environ, PWD=link)), (0, ""), "reached through a link")

    def test_other_claude_md_does_not_silence(self):
        with open(os.path.join(self.tmp, "CLAUDE.md"), "w", encoding="utf-8") as f:
            f.write("# CLAUDE.md — some other project\n")
        with open(ESSENCE, encoding="utf-8") as f:
            text = f.read()
        self.assertEqual(run_hook(self.tmp), (0, text))

    def test_unreadable_essence_shows_a_line(self):
        copy = os.path.join(self.tmp, "plugin")
        os.makedirs(os.path.join(copy, "hooks"))
        shutil.copy(HOOK, os.path.join(copy, "hooks", "essence.sh"))
        code, out = run_hook(self.tmp, os.path.join(copy, "hooks", "essence.sh"))
        self.assertEqual(code, 0)
        msg = json.loads(out)
        self.assertEqual(list(msg), ["systemMessage"])
        self.assertIn("could not be loaded", msg["systemMessage"])


class Wiring(unittest.TestCase):
    def test_manifest(self):
        with open(os.path.join(HERE, ".claude-plugin", "plugin.json"), encoding="utf-8") as f:
            m = json.load(f)
        self.assertEqual(m["name"], "tabularium-essence")
        self.assertNotIn("version", m, "no version by hand: how a release sets one is decided with the export")

    def test_hook_points_at_script(self):
        with open(os.path.join(HERE, "hooks", "hooks.json"), encoding="utf-8") as f:
            h = json.load(f)
        cmds = [c["command"] for e in h["hooks"]["SessionStart"] for c in e["hooks"]]
        self.assertEqual(cmds, ['sh "${CLAUDE_PLUGIN_ROOT}/hooks/essence.sh"'])

    def test_agent_frontmatter(self):
        with open(os.path.join(HERE, "agents", "fact-checker.md"), encoding="utf-8") as f:
            lines = f.read().splitlines()
        self.assertEqual(lines[0], "---")
        self.assertIn("name: fact-checker", lines[1:lines.index("---", 1)])


if __name__ == "__main__":
    unittest.main()
