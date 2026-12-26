#!/usr/bin/env python3
"""Self-test of fuller masking (fuller_masking.py) with the model stubbed: no Ollama, no model, no network.

Synthetic people and pages only. Parts that need Pillow (the page crop sent to the model) skip with
their reason where Pillow is absent; every other test is standard library only.

  python3 tools/private-mode/test_fuller_masking.py
"""
import hashlib
import io
import json
import os
import random
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import redact_ids as R            # noqa: E402
import fuller_masking as F        # noqa: E402
import fetch_model as M           # noqa: E402

try:
    import PIL.Image              # noqa: F401
    HAVE_PIL = True
except ImportError:
    HAVE_PIL = False

KNOWN = dict(first="Anna", last="Testowa", dob="1950-03-04", nid="", street="ul. Polna 5", postcode="00-950",
             city="Testowo", phone="600 100 200", email="anna@example.com",
             relatives=[dict(first="Jan", last="Testowy", relation="son", phone="600 300 400")])
LABEL = "IDLABELX"                # an invented printed label: no real one is ever written here


def word(text, left, top, line, width=90, height=30, conf=95):
    return dict(text=text, left=left, top=top, width=width, height=height, conf=conf, line_key=(str(line), "1", "1"))


def page_words(*rows):
    """Each row a list of texts on its own line, 50 px apart."""
    out = []
    for i, texts in enumerate(rows):
        x = 100
        for t in texts:
            out.append(word(t, x, 100 + 50 * i, i + 1, width=15 * len(t) + 10))
            x += 15 * len(t) + 30
    return out


def reply(items=(), codes=(), unreadable=(), owner="match"):
    return json.dumps(dict(items=list(items), codes=list(codes), unreadable=list(unreadable), owner=owner))


class ReplyParsing(unittest.TestCase):
    def test_fences_and_an_unclosed_brace_are_repaired(self):
        raw = '```json\n{"items": [{"category": "person_name", "text": "Anna", "line": 1}], "owner": "match"'
        got = F.parse_model_json(raw)
        self.assertEqual([i["text"] for i in got["items"]], ["Anna"])
        self.assertEqual(got["owner"], "match")

    def test_a_reply_with_no_object_raises(self):
        for raw in ("", "sorry, I cannot", "[1, 2]"):
            with self.assertRaises(ValueError, msg=raw):
                F.parse_model_json(raw)

    def test_a_category_is_read_exactly_never_guessed(self):
        for c in F.CATEGORIES:
            self.assertEqual(F.exact_category(c), c)
        for c in ("Phone", "phone number", "not a phone number", LABEL.lower() + " number", "", None, 5):
            self.assertEqual(F.exact_category(c), "other_personal", c)
        self.assertFalse(hasattr(F, "CAT_MAP") or hasattr(F, "coerce_category"), "no guessing table ships")
        got = F.parse_model_json(reply([dict(category="phone number", text="600 100 200", line=1)]))
        self.assertEqual(got["items"][0]["category"], "other_personal")
        # known difference from the lenient path (Codex re-read, P3): other_personal is placed by text, not as digits,
        # so it can mask fewer copies; the page holds, so nothing is released
        self.assertTrue(F.reply_problems(reply([dict(category="phone number", text="600 100 200", line=1)])),
                        "an off-list category holds the page")

    def test_the_reply_check_asks_only_what_the_reader_needs(self):
        item = dict(category="phone", text="600", line=2)
        ok = [reply([dict(item, box=[1, 2, 3, 4])], codes=[[1, 2, 3, 4]], unreadable=[dict(box=[1, 2, 3, 4], reason="faint")]),
              "```json\n" + reply([item]) + "\n```",                       # a complete object, fenced: nothing to repair
              reply([dict(item, line="2")]),                                 # a line given as digits
              reply([dict(item, line=2.0)]), reply([dict(item, line=" +2 ")]),   # lossless forms of the line
              reply([dict(item, box=[0.1, 0.2, 0.3, 0.4])]),                 # boxes as the placing code reads them
              reply(codes=[dict(box=[1.5, 2, 3, 4])]),                       # a code entry as a mapping
              reply(unreadable=[dict(box=[1, 2, 3, 4])]),                    # no reason: it is never read
              reply([dict(category="person_name", text="", line=0, box=[1, 2, 3, 4])])]   # no text, but a box
        for good in ok:
            with self.subTest(good=good[:50]):
                self.assertFalse(F.reply_problems(good))
        bad = ["{}", '{"items":[', "sure: " + reply(), reply()[:-1],
               reply([dict(item, category="phone number")]),                 # a category off the list
               reply([dict(category="phone", text="600")]),                   # no line
               reply([dict(item, line="two")]), reply([dict(item, line=True)]),
               reply([dict(item, line=-1)]),                                  # a line that cannot be one
               reply([dict(item, text=" ")]),                                 # the reader would drop it
               reply([dict(item, text=["600"])]), reply([5]),
               reply([dict(item, text=600)]), reply([dict(item, text=0)]),     # text must be a non-empty string
               reply([dict(item, line="--1")]), reply([dict(item, line=1.5)]),
               reply([dict(item, box=[1, 2, 3])]), reply([dict(item, box=[1, 2, "x", 4])]),
               '{"items": [], "codes": [], "unreadable": [{"box": [NaN, 0, 1, 1]}], "owner": "match"}',
               reply(codes=[[]]), reply(codes=[dict(reason="x")]),            # a code entry the reader would not count
               reply(unreadable=["faint"]), reply(owner="maybe"),
               json.dumps(dict(items=[], codes=[], owner="match")),
               # json would keep only the second "items": a listed detail lost without a hold (Codex re-read, P1)
               '{"items": [{"category": "phone", "text": "600", "line": 1}], "codes": [], "unreadable": [], "owner": "match", "items": []}']
        for b in bad:
            with self.subTest(bad=b[:50]):
                self.assertTrue(F.reply_problems(b))

    def test_the_page_count_catches_any_other_loss(self):
        raw = reply([dict(category="phone", text="600", line=1), dict(category="phone", text="700", line=1)],
                    unreadable=[dict(box=[1, 2, 3, 4])])
        parsed = F.parse_model_json(raw)
        trace = [dict(mech="anywhere"), dict(mech="unplaced_named_line")]
        self.assertFalse(F.unaccounted(raw, parsed, dict(trace=trace, unreadable=1)))
        lost = dict(parsed, items=parsed["items"][:1])                  # an item dropped by any other means
        self.assertTrue(F.unaccounted(raw, lost, dict(trace=trace[:1], unreadable=1)))
        self.assertTrue(F.unaccounted(raw, parsed, dict(trace=trace[:1], unreadable=1)), "placed nor held")
        self.assertTrue(F.unaccounted(raw, parsed, dict(trace=trace, unreadable=0)), "an unreadable report lost")

    def test_cold_review_defects(self):
        """Cold review of a78a2926 (C1): a box number too large for a float never raises; (B4) a failed re-read
        around codes keeps the codes already found."""
        self.assertIsNone(F.as_box([10 ** 400, 0, 1, 1]))
        self.assertIsNone(F.model_box([10 ** 400, 0, 1, 1], 100, 100))
        self.assertIsNone(F.model_box([float("nan"), 0, 1, 1], 100, 100))
        self.assertTrue(F.reply_problems(reply(unreadable=[dict(box=[10 ** 400, 0, 1, 1])])))
        with tempfile.TemporaryDirectory() as d, \
                mock.patch.object(F, "find_codes", return_value=([[10, 10, 50, 30]], [[10, 35, 50, 45]])), \
                mock.patch.object(F, "region_words", side_effect=RuntimeError):
            masks, holds, owner, meta = F.rules_page("p.png", [], 1000, 1400, KNOWN, LABEL,
                                                     R._pl_id_prefix(KNOWN["dob"]), tmpdir=d)
        self.assertIn([10, 10, 50, 30], masks)
        self.assertIn("codes_unavailable", holds)
        self.assertEqual(meta["n_codes"], 1)

    def test_an_invalid_line_cannot_excuse_a_second_copy(self):
        """Codex re-read, P2: one OCR occurrence, listed twice, the second with a line that was not supplied. The
        lenient placement excuses it; the shipped check holds the page."""
        words = page_words(["Anna", "Testowa"])
        n = len(F.ocr_lines(words)[0])
        raw = lambda line: reply([dict(category="person_name", text="Anna Testowa", line=1),
                                  dict(category="person_name", text="Anna Testowa", line=line)])
        self.assertTrue(F.reply_problems(raw(-1)), "a negative line: an unusable reply")
        self.assertFalse(F.reply_problems(raw(2)))
        self.assertTrue(F.lines_not_supplied(raw(2), n), "a line beyond those given: not placed (operator, 2026-11-15)")
        self.assertFalse(F.lines_not_supplied(raw(1), n))
        self.assertEqual(F.FLAG_OF["line_not_supplied"], "DETAIL_UNPLACED")

    def test_an_unknown_owner_verdict_reads_as_unsure(self):
        self.assertEqual(F.parse_model_json('{"items": [], "owner": "probably"}')["owner"], "unsure")


class Placement(unittest.TestCase):
    W, H = 1000, 1400

    def place(self, items, words, owner="match", **kw):
        parsed = F.parse_model_json(reply(items, owner=owner))
        numbered, _ = F.ocr_lines(words)
        return F.place(parsed, words, self.W, self.H, numbered, None, **kw)

    def test_a_detail_found_in_the_ocr_is_masked_without_a_hold(self):
        words = page_words(["Patient", "Anna", "Testowa"], ["Hemoglobin", "13.2"])
        boxes, holds, counts = self.place([dict(category="person_name", text="Anna Testowa", line=1)], words)
        self.assertEqual(holds, [])
        self.assertEqual(len(boxes), 1)
        x1, y1, x2, y2 = boxes[0]
        self.assertTrue(x1 <= words[1]["left"] and x2 >= words[2]["left"] + words[2]["width"])

    def test_a_detail_nothing_can_place_holds_and_paints_nothing(self):
        boxes, holds, _ = self.place([dict(category="phone", text="999 888 777", line=1)], page_words(["Patient"]))
        self.assertEqual((boxes, holds), ([], ["unplaced_item"]))

    def test_a_detail_the_ocr_never_read_is_masked_from_the_model_box_and_held(self):
        boxes, holds, _ = self.place([dict(category="case_number", text="77/2026", line=0, box=[100, 100, 200, 150])],
                                     page_words(["Patient"]))
        self.assertEqual(holds, ["unplaced_item"])
        self.assertEqual(len(boxes), 1, "own box painted (round 6's policy)")

    def test_a_titled_name_is_a_clinician_and_left_alone(self):
        words = page_words(["lek.", "Jan", "Lekarski"])
        boxes, holds, _ = self.place([dict(category="person_name", text="lek. Jan Lekarski", line=1)], words)
        self.assertEqual((boxes, holds), ([], []))

    def test_an_icd_code_window_is_never_matched(self):
        lines = F.lines_of(page_words(["I10", "E11.9"]))
        self.assertEqual(F.place_text("I10", lines), [])
        self.assertEqual(F.place_text("I10 E11.9", lines), [])

    def test_a_contradicted_owner_holds(self):
        self.assertEqual(self.place([], page_words(["x"]), owner="mismatch")[1], ["owner_mismatch"])

    def test_line0_occurrence_policy_keeps_only_unread_copies(self):
        words = page_words(["Anna", "Testowa"])
        twice = [dict(category="person_name", text="Anna Testowa", line=1)] * 2
        self.assertEqual(self.place(twice, words)[1], [], "the same occurrence listed twice")
        unread = [twice[0], dict(category="person_name", text="Anna Testowa", line=0, box=[0, 0, 100, 50])]
        self.assertEqual(self.place(unread, words)[1], ["occurrence_unplaced"])


class RulesLayer(unittest.TestCase):
    W, H = 1000, 1400

    def rules(self, words, known=KNOWN, label=LABEL):
        return F.rules(words, self.W, self.H, known, label, R._pl_id_prefix(known["dob"]))

    def test_known_names_phones_and_mails_are_masked(self):
        words = page_words(["Anna", "Testowa"], ["tel.", "600", "100", "200"], ["anna@example.com"])
        boxes, holds, owner, low = self.rules(words)
        self.assertGreaterEqual(len(boxes), 3)

    def test_another_valid_number_beside_the_label_raises_the_owner_question(self):
        other = "44051401458"          # checksum-valid, invented
        self.assertTrue(R._pl_id_checksum_ok(other))
        words = page_words([LABEL, other])
        self.assertIn("owner_mismatch", self.rules(words, known=dict(KNOWN, nid="50030412345"))[1])

    def test_a_label_of_several_words_is_read_as_one_run(self):
        other, label = "44051401458", "Idlab Xen Quor"      # checksum-valid number; an invented three-word label
        known = dict(KNOWN, nid="50030412345")
        self.assertIn("owner_mismatch", self.rules(page_words(["Idlab", "Xen", "Quor:", other]), known, label)[1])
        self.assertNotIn("owner_mismatch", self.rules(page_words(["Idlab", "Quor", other]), known, label)[1],
                         "only the whole label, its words in order and consecutive, counts")
        self.assertNotIn("owner_mismatch", self.rules(page_words(["Idlab", "Xen", "Qour", other]), known, label)[1],
                         "a run is compared exactly")

    def test_without_a_label_no_label_test_runs(self):
        words = page_words(["-", "44051401458"])          # a token that normalises to nothing
        self.assertNotIn("owner_mismatch", self.rules(words, known=dict(KNOWN, nid="50030412345"), label="")[1])


def rules_out(masks=(), holds=(), code_lines=(), n_codes=0):
    return list(masks), list(holds), "unsure", dict(code_lines=list(code_lines), n_codes=n_codes)


def model_out(boxes=(), holds=(), counts=None):
    return dict(boxes=list(boxes), holds=list(holds), counts=counts or {})


class Union(unittest.TestCase):
    def test_it_only_adds(self):
        boxes, holds = F.union(rules_out([[0, 0, 10, 10]], ["low_conf_digits"]),
                               model_out([[20, 20, 30, 30]], ["model_unreadable"]))
        self.assertEqual(boxes, [[0, 0, 10, 10], [20, 20, 30, 30]])
        self.assertEqual(holds, ["low_conf_digits", "model_unreadable"])

    def test_a_sticker_copy_on_a_masked_printed_line_is_excused(self):
        counts = dict(extra_copies=1, extra_copies_unread_case=1, unread_case_boxes=[[100, 100, 200, 130]])
        line = [[110, 135, 300, 160]]
        self.assertEqual(F.union(rules_out(code_lines=line, n_codes=1), model_out(holds=["occurrence_unplaced"], counts=counts)),
                         ([[100, 100, 200, 130]], []), "excused, and masked")
        far = [[600, 600, 700, 630]]
        self.assertEqual(F.union(rules_out(code_lines=far, n_codes=1), model_out(holds=["occurrence_unplaced"], counts=counts))[1],
                         ["occurrence_unplaced"])
        self.assertEqual(F.union(rules_out(code_lines=line, n_codes=1),
                                 model_out(holds=["occurrence_unplaced", "unplaced_item"], counts=counts))[1],
                         ["occurrence_unplaced", "unplaced_item"], "excused only when it is the one hold")

    def test_a_code_the_reader_missed_holds(self):
        self.assertEqual(F.union(rules_out(n_codes=0), model_out(counts=dict(codes_reported=1)))[1], ["code_gap"])
        self.assertEqual(F.union(rules_out(n_codes=1), model_out(counts=dict(codes_reported=1)))[1], [])

    def test_every_hold_has_a_flag(self):
        holds = {"unplaced_item", "occurrence_unplaced", "code_gap", "model_unreadable", "low_conf_digits",
                 "model_failed", "model_truncated", "reply_malformed", "reply_unaccounted", "line_not_supplied",
                 "ocr_lines_left_out", "codes_unavailable", "owner_mismatch", "label_no_candidate"}
        self.assertEqual(set(F.FLAG_OF), holds)
        self.assertTrue(set(F.FLAG_OF.values()) <= R.HOLD_FLAGS)


class LocalOnly(unittest.TestCase):
    def test_only_loopback_is_accepted(self):
        for base in ("http://example.com:11434", "https://127.0.0.1:11434", "http://10.0.0.2:11434", "http://localhost:11434"):
            with self.assertRaises(ValueError, msg=base):
                F.OllamaClient(base)
        F.OllamaClient("http://127.0.0.1:11434")
        F.OllamaClient("http://[::1]:11434")

    def test_proxy_settings_are_ignored(self):
        with mock.patch.dict(os.environ, {"HTTP_PROXY": "http://10.9.9.9:3128", "http_proxy": "http://10.9.9.9:3128"}):
            c = F.OllamaClient()
        # an empty ProxyHandler leaves the opener with no proxy route at all, whatever the environment says
        self.assertFalse([h for h in c._open.__self__.handlers if getattr(h, "proxies", None)])

    def test_a_redirect_is_refused_and_never_followed(self):
        import http.server, threading, urllib.error
        hits = []

        class Elsewhere(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                hits.append(self.path); self.send_response(200); self.end_headers(); self.wfile.write(b"{}")
            log_message = lambda *a: None

        class Redirecting(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                self.send_response(302); self.send_header("Location", "http://127.0.0.1:%d/x" % far.server_port)
                self.end_headers()
            do_POST = do_GET
            log_message = lambda *a: None
        far = http.server.HTTPServer(("127.0.0.1", 0), Elsewhere)
        near = http.server.HTTPServer(("127.0.0.1", 0), Redirecting)
        for srv in (far, near):
            threading.Thread(target=srv.serve_forever, daemon=True).start()
            self.addCleanup(srv.server_close); self.addCleanup(srv.shutdown)
        c = F.OllamaClient("http://127.0.0.1:%d" % near.server_port, timeout=5)
        with self.assertRaises(urllib.error.HTTPError):
            c.version()
        with self.assertRaises(urllib.error.HTTPError):
            c.chat("m", "p")
        self.assertEqual(hits, [], "the redirect's target was never asked")

    def test_the_digest_is_read_by_name_never_by_listing(self):
        with tempfile.TemporaryDirectory() as store:
            p = os.path.join(store, "manifests", "registry.ollama.ai", "library", "qwen3.5")
            os.makedirs(p)
            with open(os.path.join(p, "9b"), "wb") as fh:
                fh.write(b"manifest")
            with mock.patch.dict(os.environ, {"OLLAMA_MODELS": store}), mock.patch("os.listdir") as ls, \
                    mock.patch("os.scandir") as sd:
                d = F.OllamaClient().digest("qwen3.5:9b")
            self.assertEqual(len(d), 64)
            ls.assert_not_called(); sd.assert_not_called()
            with mock.patch.dict(os.environ, {"OLLAMA_MODELS": store}):
                self.assertIsNone(F.OllamaClient().digest("absent:1b"))


class ShippedPath(unittest.TestCase):
    """ADR-0082, cold review of be043c6f (P2-2): page() runs each papers' path exactly as the benchmark measured it:
    the Polish date-of-birth prefix for both, the US switch and prompt usc3 for US pages only, and the switch put back
    afterwards."""
    def _page(self, us):
        seen = {}

        def rules_page(png, words, W, H, known, label, prefix, **k):
            seen["rules"] = (prefix, F.US_RULES)
            return [], [], "unsure", {}

        def model_page(png, words, known, client, **k):
            seen["model"] = k.get("prompt")
            seen["tag"] = k.get("model")
            return dict(boxes=[], holds=[], counts={}, owner="unsure")
        with mock.patch.object(F, "rules_page", side_effect=rules_page), \
                mock.patch.object(F, "model_page", side_effect=model_page), \
                mock.patch.object(F, "union", return_value=([], [])):
            F.page("p.png", [], 1, 1, KNOWN, LABEL, None, tmpdir="t", us=us, model=F.MODELS[1][0])
        return seen

    def test_us_pages_run_the_measured_us_path(self):
        seen = self._page(True)
        self.assertEqual(seen["rules"], (R._pl_id_prefix(KNOWN["dob"]), True))
        self.assertEqual(seen["model"], F.PROMPT_US)
        self.assertEqual(seen["tag"], "qwen3.5:9b-q4_K_M", "the model preflight chose")
        self.assertFalse(F.US_RULES, "the switch is put back")

    def test_polish_pages_run_the_measured_polish_path(self):
        seen = self._page(False)
        self.assertEqual(seen["rules"], (R._pl_id_prefix(KNOWN["dob"]), False))
        self.assertEqual(seen["model"], F.PROMPT_PL)


class Preflight(unittest.TestCase):
    A, B = (m for m, _ in F.MODELS)

    def run_preflight(self, which="/usr/bin/zbarimg", version="0.40.16", digests=None):
        """`digests`: each model tag's manifest sha256 on this pretend Mac (absent: not installed); by default
        only the measured qwen3.5:9b."""
        digests = dict(F.MODELS[:1]) if digests is None else digests
        asked = []

        def ver(self):
            if isinstance(version, Exception):
                raise version
            return version

        def digest(self, m):
            asked.append(m)
            return digests.get(m)
        with mock.patch.object(F.shutil, "which", return_value=which), \
                mock.patch.object(F.OllamaClient, "version", ver), \
                mock.patch.object(F.OllamaClient, "digest", digest):
            c = F.preflight()
        self.asked = asked
        return c

    def test_the_two_accepted_models(self):
        self.assertEqual(F.MODELS, (
            ("qwen3.5:9b", "6488c96fa5faab64bb65cbd30d4289e20e6130ef535a93ef9a49f42eda893ea7"),
            ("qwen3.5:9b-q4_K_M", "7dd7bb310c1f18ad132c7fd72e73d4f6cff2e916c596a818701d2a1269037c7f")))
        self.assertEqual(tuple(m for m, _ in F.MODELS), R.MASKING_MODELS, "the manifest check knows the same tags")

    @unittest.skipUnless(HAVE_PIL, "Pillow is not installed here")
    def test_all_present_gives_a_client(self):
        c = self.run_preflight()
        self.assertIsInstance(c, F.OllamaClient)
        self.assertEqual(c.model, self.A)

    @unittest.skipUnless(HAVE_PIL, "Pillow is not installed here")
    def test_the_measured_model_first_else_the_q4_build(self):
        both = dict(F.MODELS)
        self.assertEqual(self.run_preflight(digests=both).model, self.A)
        self.assertEqual(self.asked, [self.A], "the second is not looked at once the first is there")
        self.assertEqual(self.run_preflight(digests={self.B: both[self.B]}).model, self.B)
        self.assertEqual(self.run_preflight(digests={self.A: "f" * 64, self.B: both[self.B]}).model, self.B,
                         "other weights under the first tag: the second measured model runs")

    @unittest.skipUnless(HAVE_PIL, "Pillow is not installed here")
    def test_each_missing_piece_refuses_with_its_name(self):
        for kw, word in ((dict(which=None), "zbar"), (dict(version=OSError("refused")), "Ollama"),
                         (dict(digests={}), "not installed"), (dict(digests={self.A: "f" * 64}), "not the weights"),
                         (dict(digests={self.B: "f" * 64}), "not the weights"),
                         (dict(digests={self.B: dict(F.MODELS)[self.A]}), "not the weights")):
            with self.assertRaises(F.Unavailable, msg=word) as cm:
                self.run_preflight(**kw)
            self.assertIn(word, str(cm.exception))

    @unittest.skipUnless(HAVE_PIL, "Pillow is not installed here")
    def test_refusals_name_the_tag_to_install(self):
        with self.assertRaises(F.Unavailable) as cm:
            self.run_preflight(digests={})
        self.assertEqual(str(cm.exception), "the model qwen3.5:9b is not installed in Ollama", "the one setup installs")
        with self.assertRaises(F.Unavailable) as cm:
            self.run_preflight(digests={self.A: "f" * 64})
        self.assertEqual(str(cm.exception), "the installed qwen3.5:9b is not the weights private mode was measured with")
        with self.assertRaises(F.Unavailable) as cm:
            self.run_preflight(digests={self.A: "f" * 64, self.B: "e" * 64})
        self.assertEqual(str(cm.exception), "the installed qwen3.5:9b and qwen3.5:9b-q4_K_M are not the weights "
                                            "private mode was measured with")

    def test_page_masks_only_with_a_measured_model(self):
        with self.assertRaises(ValueError):
            F.page("p.png", [], 1, 1, KNOWN, LABEL, None, tmpdir="t", model="qwen3.5:latest")

    @unittest.skipUnless(HAVE_PIL, "Pillow is not installed here")
    def test_another_pillow_version_refuses(self):
        import PIL
        with mock.patch.object(PIL, "__version__", "99.0.0"):
            with self.assertRaises(F.Unavailable) as cm:
                self.run_preflight()
        self.assertIn(F.PILLOW_VERSION, str(cm.exception))
        self.assertIn("pillow==" + F.PILLOW_VERSION, str(cm.exception))

    def test_the_install_line_follows_the_interpreter(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(F.pillow_install((3, 9), d), (False, "private mode's masking needs Python 3.10 or newer (brew install python)"))
            self.assertEqual(F.pillow_install((3, 15), d), (True, "python3 -m pip install --user pillow==12.3.0"))
            open(os.path.join(d, "EXTERNALLY-MANAGED"), "w").close()
            self.assertEqual(F.pillow_install((3, 15), d),
                             (True, "python3 -m pip install --user --break-system-packages pillow==12.3.0"))

    def test_an_old_python_refuses_naming_the_floor(self):
        with mock.patch.object(F, "pillow_install", return_value=(False, "private mode's masking needs Python 3.10 or newer (brew install python)")):
            with self.assertRaises(F.Unavailable) as cm:
                F.preflight()
        self.assertIn("3.10 or newer", str(cm.exception))

    def test_missing_pillow_refuses(self):
        with mock.patch.dict(sys.modules, {"PIL": None, "PIL.Image": None}):
            with self.assertRaises(F.Unavailable) as cm:
                F.preflight()
        self.assertIn("Pillow", str(cm.exception))


class FetchModel(unittest.TestCase):
    """fetch_model.py: the measured build rebuilt from its pieces by digest, each checked before it is kept, the
    manifest written last. A local server stands in for Ollama's registry, serving invented pieces."""

    def test_the_measured_pieces_rebuild_the_pinned_manifest(self):
        body = M.manifest()
        self.assertEqual(hashlib.sha256(body).hexdigest(), F.MODELS[0][1], "byte for byte the measured manifest")
        self.assertEqual(len(body), 709)
        self.assertEqual(sum(s for _, _, s in M.PIECES), 6594474711)

    def setUp(self):
        import http.server, threading
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.store = tmp.name
        self.data = [b"{\"config\":1}", b"weights " * 5000, b"licence", b"{}"]
        self.pieces = tuple((m, "sha256:" + hashlib.sha256(b).hexdigest(), len(b))
                            for (m, _, _), b in zip(M.PIECES, self.data))
        self.pin = hashlib.sha256(M.manifest(self.pieces)).hexdigest()
        self.serve = {d: b for (_, d, _), b in zip(self.pieces, self.data)}
        self.hits = hits = []
        serve = self.serve

        class Registry(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                d = self.path.rsplit("/", 1)[-1]
                hits.append((d, self.headers.get("Range")))
                if d not in serve:
                    self.send_response(404); self.end_headers(); return
                b, start = serve[d], 0
                rng = self.headers.get("Range")
                if rng:
                    start = int(rng.split("=")[1].rstrip("-"))
                self.send_response(206 if rng else 200)
                self.send_header("Content-Length", str(len(b) - start)); self.end_headers()
                self.wfile.write(b[start:])
            log_message = lambda *a: None
        srv = http.server.HTTPServer(("127.0.0.1", 0), Registry)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        self.addCleanup(srv.server_close); self.addCleanup(srv.shutdown)
        self.base = "http://127.0.0.1:%d/v2/library/qwen3.5/blobs/" % srv.server_port
        env = mock.patch.dict(os.environ, {"OLLAMA_MODELS": self.store, "no_proxy": "*", "NO_PROXY": "*"})
        env.start(); self.addCleanup(env.stop)
        self.manifest = F.manifest_path(M.MODEL)

    def install(self):
        with mock.patch("sys.stdout", new_callable=io.StringIO):
            return M.install(base=self.base, pieces=self.pieces, pin=self.pin)

    def blob(self, digest):
        return os.path.join(self.store, "blobs", digest.replace(":", "-"))

    def test_fetched_by_digest_checked_and_installed_under_the_pin(self):
        self.assertTrue(self.install().startswith("ok      masking's model qwen3.5:9b, the weights"))
        self.assertEqual(F.OllamaClient().digest(M.MODEL), self.pin, "preflight's own reading finds the pin")
        for (_, d, _), b in zip(self.pieces, self.data):
            with open(self.blob(d), "rb") as fh:
                self.assertEqual(fh.read(), b)
        self.assertEqual(sorted(os.listdir(os.path.join(self.store, "blobs"))),
                         sorted(d.replace(":", "-") for _, d, _ in self.pieces), "no partial or temporary file left")
        self.assertEqual(sorted(d for d, _ in self.hits), sorted(self.serve))
        del self.hits[:]
        self.install()
        self.assertEqual(self.hits, [], "installed already: nothing is fetched")

    def test_pieces_in_the_store_are_checked_not_fetched(self):
        os.makedirs(os.path.join(self.store, "blobs"))
        for (_, d, _), b in zip(self.pieces, self.data):
            with open(self.blob(d), "wb") as fh:
                fh.write(b if d != self.pieces[2][1] else b"damaged")
        self.install()
        self.assertEqual([d for d, _ in self.hits], [self.pieces[2][1]], "only the damaged piece is fetched again")
        self.assertEqual(F.OllamaClient().digest(M.MODEL), self.pin)

    def test_a_piece_that_is_not_the_measured_one_installs_nothing(self):
        self.serve[self.pieces[1][1]] = b"y" * len(self.data[1])           # the same size, other bytes
        with self.assertRaises(M.Refused) as cm:
            self.install()
        self.assertEqual(str(cm.exception), "a piece Ollama's registry sent is not the measured one")
        self.assertFalse(os.path.exists(self.manifest), "nothing under the tag")
        self.assertFalse(os.path.exists(self.blob(self.pieces[1][1])))
        self.assertFalse(os.path.exists(self.blob(self.pieces[1][1]) + "-partial"))

    def test_a_piece_the_registry_no_longer_serves_leaves_the_tag_as_it_was(self):
        del self.serve[self.pieces[3][1]]
        os.makedirs(os.path.dirname(self.manifest))
        with open(self.manifest, "wb") as fh:
            fh.write(b"other weights")
        with self.assertRaises(M.Refused) as cm:
            self.install()
        self.assertEqual(str(cm.exception), "Ollama's registry no longer serves one of its pieces")
        with open(self.manifest, "rb") as fh:
            self.assertEqual(fh.read(), b"other weights")
        with mock.patch("sys.stdout", new_callable=io.StringIO) as out, \
                mock.patch.object(M, "install", side_effect=cm.exception):
            self.assertEqual(M.main([]), 1)
        self.assertEqual(out.getvalue(), "note: masking's measured model was not installed: Ollama's registry no "
                                         "longer serves one of its pieces\n")

    def test_other_weights_under_the_tag_are_replaced_and_said(self):
        os.makedirs(os.path.dirname(self.manifest))
        with open(self.manifest, "wb") as fh:
            fh.write(b"other weights")
        self.assertTrue(self.install().endswith("; it replaced other weights under that tag"))
        self.assertEqual(F.OllamaClient().digest(M.MODEL), self.pin)

    def test_a_pinned_manifest_with_a_piece_gone_is_repaired(self):
        self.install()
        os.remove(self.blob(self.pieces[2][1]))
        del self.hits[:]
        self.assertNotIn("replaced", self.install(), "a repair replaces no other weights")
        self.assertEqual([d for d, _ in self.hits], [self.pieces[2][1]], "only the missing piece is fetched")

    def test_a_fetch_cut_short_resumes(self):
        d = self.pieces[1][1]
        os.makedirs(os.path.join(self.store, "blobs"))
        with open(self.blob(d) + "-partial", "wb") as fh:
            fh.write(self.data[1][:1000])
        self.install()
        self.assertIn((d, "bytes=1000-"), self.hits)
        self.assertEqual(F.OllamaClient().digest(M.MODEL), self.pin)

    def test_a_fetch_cut_short_keeps_its_part_and_says_so(self):
        d, full = self.pieces[1][1], self.data[1]
        self.serve[d] = full[:1000]                                       # the connection closes early
        with self.assertRaises(M.Refused) as cm:
            self.install()
        self.assertEqual(str(cm.exception), "the download stopped; run this step again to resume it")
        with open(self.blob(d) + "-partial", "rb") as fh:
            self.assertEqual(fh.read(), full[:1000], "kept for the next run")
        self.assertFalse(os.path.exists(self.manifest))
        self.serve[d] = full
        self.install()
        self.assertIn((d, "bytes=1000-"), self.hits)
        self.assertEqual(F.OllamaClient().digest(M.MODEL), self.pin)

    def test_a_pin_the_pieces_do_not_rebuild_fetches_nothing(self):
        with self.assertRaises(M.Refused):
            with mock.patch("sys.stdout", new_callable=io.StringIO):
                M.install(base=self.base, pieces=self.pieces, pin="0" * 64)
        self.assertEqual(self.hits, [])
        self.assertFalse(os.path.exists(self.manifest))

    def test_bad_usage(self):
        with mock.patch("sys.stderr", new_callable=io.StringIO):
            self.assertEqual(M.main(["--now"]), 64)


@unittest.skipUnless(HAVE_PIL, "Pillow is not installed here")
class ModelPage(unittest.TestCase):
    def setUp(self):
        from PIL import Image
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.png = os.path.join(self.tmp.name, "p.png")
        Image.new("RGB", (800, 1000), "white").save(self.png)
        p = mock.patch.object(F, "find_codes", return_value=[])
        p.start(); self.addCleanup(p.stop)

    def run_page(self, fetch):
        return F.model_page(self.png, page_words(["Anna", "Testowa"]), KNOWN, None, fetch=fetch, tmpdir=self.tmp.name)

    def test_the_prompt_carries_the_ocr_lines_and_the_known_person(self):
        seen = {}

        def fetch(text, image_b64, timing):
            seen.update(text=text, image=image_b64)
            return reply()
        out = self.run_page(fetch)
        self.assertEqual(out["holds"], [])
        self.assertIn("1: Anna Testowa", seen["text"])
        self.assertIn("Jan Testowy (son), tel. 600 300 400", seen["text"])
        self.assertTrue(seen["image"])

    def test_an_unreadable_reply_holds(self):
        out = self.run_page(lambda t, i, timing: "no JSON here")
        self.assertEqual((out["holds"], out["boxes"], out["failed"]), (["model_failed"], [], True))

    def test_a_silent_server_holds(self):
        def fetch(t, i, timing):
            raise ConnectionRefusedError
        self.assertEqual(self.run_page(fetch)["holds"], ["model_failed"])

    def test_a_malformed_reply_holds(self):
        dup = '{"items": [{"category": "phone", "text": "600", "line": 1}], "codes": [], "unreadable": [], "owner": "match", "items": []}'
        blank = reply([dict(category="person_name", text=" ", line=1)])
        for raw in ("{}", '{"items":[', dup, blank):
            with self.subTest(raw=raw):
                holds = self.run_page(lambda t, i, timing: raw)["holds"]
                self.assertIn("reply_malformed", holds)
                self.assertEqual({F.FLAG_OF[h] for h in holds}, {"MODEL_REPLY_UNREADABLE"})

    def test_a_line_beyond_those_given_holds_as_not_placed(self):
        raw = reply([dict(category="phone", text="999 888 777", line=23)])
        out = self.run_page(lambda t, i, timing: raw)
        self.assertIn("line_not_supplied", out["holds"])
        self.assertNotIn("reply_malformed", out["holds"])
        self.assertNotIn("reply_unaccounted", out["holds"], "the item is still counted")
        self.assertEqual({F.FLAG_OF[h] for h in out["holds"]}, {"DETAIL_UNPLACED"})

    def test_an_item_lost_between_reading_and_placing_holds(self):
        good = reply([dict(category="phone", text="600", line=1)])
        orig = F.parse_model_json
        with mock.patch.object(F, "parse_model_json", lambda *a, **k: dict(orig(*a, **k), items=[])):
            self.assertEqual(self.run_page(lambda t, i, timing: good)["holds"], ["reply_unaccounted"])

    def test_ocr_lines_left_out_of_the_models_input_hold(self):
        many = [word("w%d" % i, 100, 10 * i, i) for i in range(1, 95)]
        self.assertTrue(F.ocr_left_out(many))
        self.assertTrue(F.ocr_left_out([word("x" * 201, 100, 100, 1)]))
        self.assertFalse(F.ocr_left_out(page_words(["Anna", "Testowa"])))
        out = F.model_page(self.png, many, KNOWN, None, fetch=lambda t, i, timing: reply(), tmpdir=self.tmp.name)
        self.assertEqual(out["holds"], ["ocr_lines_left_out"])
        self.assertEqual(F.FLAG_OF["ocr_lines_left_out"], "DETAIL_UNPLACED")

    def test_a_reply_cut_off_at_the_cap_holds(self):
        def fetch(t, i, timing):
            timing["done_reason"] = "length"
            return reply()
        self.assertEqual(self.run_page(fetch)["holds"], ["model_truncated"])

    def test_the_code_reader_failing_holds(self):
        with mock.patch.object(F, "find_codes", side_effect=RuntimeError):
            self.assertEqual(self.run_page(lambda t, i, timing: reply())["holds"], ["codes_unavailable"])

    def test_the_frozen_settings_go_to_the_server(self):
        client = mock.Mock()
        client.chat.return_value = dict(content=reply(), done_reason="stop")
        F.model_page(self.png, page_words(["x"]), KNOWN, client, tmpdir=self.tmp.name)
        args, kw = client.chat.call_args
        self.assertEqual(args[0], F.MODEL)
        self.assertEqual(kw["options"], F.OPTIONS)
        self.assertFalse(kw["think"])
        self.assertEqual(kw["schema"], F.REPLY_SCHEMA)


class KnownFromIdentity(unittest.TestCase):
    """The tool's only source of the person's details is their identity file (identity.py)."""
    def person(self, classes):
        import identity
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        with open(os.path.join(d, "profile.md"), "w", encoding="utf-8") as fh:
            fh.write("## Identity\n- Private mode %s ⟨id-scheme pl-id⟩\n" % identity.MARK)
        data = identity.empty()
        for cls, vals in classes.items():
            identity.add(data, cls, vals, __import__("datetime").date(2026, 11, 1))
        identity.write(d, data)
        return d

    def test_it_builds_the_record_from_the_file(self):
        d = self.person(dict(patient_names=[dict(given="Anna", family="Testowa"), dict(given="Anna", family="Dawna")],
                             dob=["1950-03-04"], other_names=[dict(given="Jan", family="Testowy")],
                             phones=["600 100 200", "22 555 66 77"], emails=["anna@example.com"],
                             addresses=["ul. Polna 5, 00-950 Testowo"]))
        k = F.known_from_identity(d)
        self.assertEqual((k["first"], k["last"], k["dob"], k["nid"], k["phone"], k["email"]),
                         ("Anna", "Testowa", "1950-03-04", "", "600 100 200", "anna@example.com"))
        self.assertEqual(k["phones_extra"], ["22 555 66 77"])
        self.assertEqual([(r["first"], r["last"]) for r in k["relatives"]], [("Anna", "Dawna"), ("Jan", "Testowy")])
        line = F.relatives_line(k)
        self.assertEqual(line, "Anna Dawna (the person's other name); Jan Testowy")
        text = F.PROMPT_PL.format(rels=line, ocr="1: x", **dict({x: k[x] for x in
                                  ("first", "last", "dob", "street", "postcode", "city", "phone", "email")}, nid="not on file"))
        self.assertIn("national ID: not on file", text)

    def test_a_broken_file_is_unreadable_not_too_few(self):
        import identity
        d = self.person(dict(patient_names=[dict(given="Anna", family="Testowa")], dob=["1950-03-04"]))
        with open(os.path.join(d, identity.IDENTITY_NAME), "w") as fh:
            fh.write("{not json")
        with self.assertRaises(F.IdentityUnreadable):
            F.known_from_identity(d)
        with self.assertRaises(identity.Unreadable):
            identity.load(d)

    def test_no_file_or_no_name_or_no_dob_refuses(self):
        d = tempfile.mkdtemp(); self.addCleanup(__import__("shutil").rmtree, d)
        with self.assertRaises(F.NoKnownDetails):
            F.known_from_identity(d)
        with self.assertRaises(F.NoKnownDetails):
            F.known_from_identity(self.person(dict(dob=["1950-03-04"])))
        with self.assertRaises(F.NoKnownDetails):
            F.known_from_identity(self.person(dict(patient_names=[dict(given="Anna", family="Testowa")])))

    def test_without_the_whole_number_the_prefix_tells_another_persons(self):
        k = F.known_from_identity(self.person(dict(patient_names=[dict(given="Anna", family="Testowa")],
                                                   dob=["1944-05-14"])))
        mine = "44051401458"                       # opens with this person's date-of-birth prefix (invented)
        other = pl_number("5003041234")
        self.assertTrue(R._pl_id_checksum_ok(mine) and R._pl_id_checksum_ok(other))
        rules = lambda n: F.rules(page_words([LABEL, n]), 1000, 1400, k, LABEL, R._pl_id_prefix(k["dob"]))[1]
        self.assertNotIn("owner_mismatch", rules(mine), "the person's own number is not another person's")
        self.assertIn("owner_mismatch", rules(other))

    def test_no_phone_or_mail_recorded_raises_no_question(self):
        k = F.known_from_identity(self.person(dict(patient_names=[dict(given="Anna", family="Testowa")],
                                                   dob=["1950-03-04"])))
        words = page_words(["Pacjent:", "Anna", "Testowa"], ["tel.", "600", "100", "200"], ["anna@example.com"])
        self.assertEqual(F.owner_evidence(words, 1400, k), [])


def pl_number(head10):
    """An invented 11-digit number with a valid check digit (weights 1,3,7,9 repeated)."""
    return head10 + str((10 - sum(int(c) * w for c, w in zip(head10, (1, 3, 7, 9) * 3)) % 10) % 10)


class ShippedPathFixes(unittest.TestCase):
    """Cold review of a78a2926 (operator, 2026-11-15): B1, B3, A1, A3 and A4 on the shipped path."""
    W, H = 1000, 1400

    def mismatch(self, rows, nid):
        known = dict(KNOWN, nid=nid, dob="1950-03-04")
        return "owner_mismatch" in F.rules(page_words(*rows), self.W, self.H, known, LABEL,
                                           R._pl_id_prefix(known["dob"]))[1]

    def test_b1_own_number_beside_a_date_or_phone_stays_clean_another_is_caught(self):
        """Also with the tool's own input, no whole number (nid empty, prefix comparison): the cold review measured
        170/500 false questions there before B1."""
        rng = random.Random(7)
        false, missed = 0, 0
        for _ in range(200):
            own = pl_number("500304" + "%04d" % rng.randrange(10000))
            other = pl_number("%02d%02d%02d" % (rng.randrange(60, 99), rng.randrange(1, 13), rng.randrange(1, 29))
                              + "%04d" % rng.randrange(10000))
            phone = ["tel."] + ["%03d" % rng.randrange(*r) for r in ((500, 900), (1000,), (1000,))]
            for nid in (own, ""):
                false += sum(self.mismatch([[LABEL, own] + extra], nid) for extra in (["04.03.1950"], phone))
                missed += not self.mismatch([[LABEL, other]], nid)
            missed += not self.mismatch([[LABEL, other[:5], other[5:]]], own)
        self.assertEqual((false, missed), (0, 0))

    def covered(self, words, known):
        boxes = F.rules(words, self.W, self.H, known, LABEL, R._pl_id_prefix(known["dob"]))[0]
        inside = lambda w, b: b[0] <= w["left"] and b[1] <= w["top"] and b[0] + b[2] >= w["left"] + w["width"] \
            and b[1] + b[3] >= w["top"] + w["height"]
        return [w["text"] for w in words if any(inside(w, b) for b in boxes)]

    def test_names_with_several_parts_are_compared_part_by_part(self):
        # cold review of the port (finding 4): "Anna Maria" and "Nowak-Testowa" reached the rules as one squashed word
        known = dict(KNOWN, first="Anna Maria", last="Nowak-Testowa", relatives=[])
        words = page_words(["Pacjentka", "Anna", "Maria", "Testowa"], ["Wypis:", "NOWAK", "-", "TESTOWA"])
        got = self.covered(words, known)
        for w in ("Anna", "Maria", "Testowa", "NOWAK", "TESTOWA"):
            self.assertIn(w, got)

    def test_kept_id_and_case_numbers_are_matched_by_value(self):
        # cold review of the port (finding 5): kept numbers were never compared with the page
        known = dict(KNOWN, numbers_extra=["ABC123456", "KS 48213 907"])
        words = page_words(["Dokument", "ABC123456"], ["Sprawa", "KS", "48213", "907"], ["Hemoglobina", "13.2"])
        got = self.covered(words, known)
        for w in ("ABC123456", "KS", "48213", "907"):
            self.assertIn(w, got)
        self.assertNotIn("13.2", got)

    def test_b3_digit_rich_counts_real_digits(self):
        faint = [dict(word("GASTROSKOPIA", 100, 100, 1), conf=20)]
        self.assertFalse(F.rules(faint, self.W, self.H, KNOWN, LABEL, R._pl_id_prefix(KNOWN["dob"]))[3])
        digits = [dict(word("4815162342", 100, 100, 1), conf=20)]
        self.assertTrue(F.rules(digits, self.W, self.H, KNOWN, LABEL, R._pl_id_prefix(KNOWN["dob"]))[3])

    def test_a1_a_garbled_second_copy_on_the_named_line_holds(self):
        words = page_words(["Nr", "ksiegi", "12345/2026"], ["Diagnoza", "I10"], ["l2E45/2O26"])
        numbered, _ = F.ocr_lines(words)
        parsed = F.parse_model_json(reply([dict(category="case_number", text="12345/2026", line=1),
                                           dict(category="case_number", text="12345/2026", line=3)]))
        self.assertEqual(F.place(parsed, words, self.W, self.H, numbered, None)[1], ["occurrence_unplaced"])
        clean = page_words(["Nr", "ksiegi", "12345/2026"], ["Diagnoza", "I10"], ["Kontrola"])
        twice = F.parse_model_json(reply([dict(category="case_number", text="12345/2026", line=1)] * 2))
        self.assertEqual(F.place(twice, clean, self.W, self.H, F.ocr_lines(clean)[0], None)[1],
                         [], "the same copy listed twice still releases")

    def test_a4_an_item_called_barcode_holds(self):
        self.assertTrue(F.reply_problems(reply([dict(category="barcode", text="590123412345", line=2)])))
        self.assertFalse(F.reply_problems(reply(codes=[[1, 2, 3, 4]])), "codes go in codes")


class WorkFolder(unittest.TestCase):
    def test_page_copies_need_an_existing_work_folder(self):
        for call in (lambda: F.find_codes("p.png"), lambda: F.region_words("p.png", [], []),
                     lambda: F.read_regions("p.png", [], []), lambda: F.rules_page("p.png", [], 1, 1, KNOWN, LABEL, ""),
                     lambda: F.model_page("p.png", [], KNOWN), lambda: F.page("p.png", [], 1, 1, KNOWN, LABEL, None)):
            with self.assertRaises(TypeError, msg="the work folder is a required argument"):
                call()
        for bad in (None, "", "/nonexistent/folder"):
            with self.assertRaises(ValueError, msg=bad):
                F._work_dir(bad)
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(F._work_dir(d), d)
            link = os.path.join(d, "link"); os.symlink(d, link)
            with self.assertRaises(ValueError):
                F._work_dir(link)


class FrozenVariant(unittest.TestCase):
    def test_the_frozen_settings(self):
        self.assertEqual((F.MODEL, F.MODEL_DIGEST, F.MAX_SIDE), ("qwen3.5:9b", F.MODELS[0][1], 1600))
        self.assertEqual(F.OPTIONS, {"temperature": 0, "seed": 42, "num_ctx": 16384, "num_predict": 1500})

    def test_the_prompt_fills_every_slot(self):
        slots = ("first", "last", "dob", "nid", "street", "postcode", "city", "phone", "email", "rels", "ocr")
        F.PROMPT_PL.format(**{k: "v" for k in slots})        # a slot left out raises KeyError
        for k in slots:
            with self.assertRaises(KeyError, msg=k):
                F.PROMPT_PL.format(**{j: "v" for j in slots if j != k})


if __name__ == "__main__":
    unittest.main(verbosity=1)
