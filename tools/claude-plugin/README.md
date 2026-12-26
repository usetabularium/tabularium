# tools/claude-plugin — the essence plugin

A Claude plugin that brings Tabularium's way of thinking about one person's care to any session, for
questions only: it keeps no records. The full product, with records, guards and checks, stays the
folder install.

- `essence.md` — the rules. A session-start hook adds it to every session, again after compaction.
  Hook context is capped at 10,000 characters; past it a session sees only a short preview, so the test
  holds the text to 9,500. Grow past that by shortening, or by two hooks whose texts each stand alone
  (hook order varies).
- `hooks/essence.sh` — the hook, in plain POSIX shell, so it needs no Python. Adds nothing when the
  folder it runs in or one above it holds this repository's care contract, which already applies
  there.
- `agents/fact-checker.md` — a fresh-context check of an answer against the sources it relied on. A
  plugin cannot hide its agents by folder, so it stays listed inside a folder install too.
- `.claude-plugin/plugin.json` — the manifest. It sets no version, so an update takes the public
  repository's newest commit, and each public commit is a release
  (`checks/topics/relay-and-export.md` → *The release export*). The repository's
  `.claude-plugin/marketplace.json` lists it.

To install it in Claude Code, run in a session:

```text
/plugin marketplace add https://github.com/usetabularium/tabularium.git
/plugin install tabularium-essence@tabularium
```

Automatic updates are off by default for this marketplace, so an install keeps the text it came with
until you update it by hand: in your shell, `claude plugin update tabularium-essence@tabularium`.
To turn them on, run `/plugin` in a session, open the **Marketplaces** tab, select `tabularium` and
switch auto-update on. Claude Code then updates the plugin once per session, a few minutes after your
first message; the new text reaches your next session; `/reload-plugins` does not add it.

Supported on macOS in two places: Claude Code in the terminal, and a local session in the Code tab of
the Claude desktop app. Supported means one real session there showed the whole rules text arriving.
No other surface has been checked.

To try a local copy, open a session in a folder outside any Tabularium checkout with
`claude --plugin-dir <this folder>`. Test: `python3 tools/claude-plugin/test_claude_plugin.py`.
