#!/usr/bin/env python3
"""tools/private-mode/fetch_model.py — install the local model private mode's masking was measured with (ADR-0082).

Ollama's registry tag qwen3.5:9b now serves other weights, but the registry still serves each of the measured
build's four pieces by its sha256. This fetches each piece by that digest into this Mac's Ollama store, checks its
size and sha256 before it takes its name there, and then writes the manifest the measured build had, whose sha256
is masking's pin (fuller_masking.MODELS[0]). A piece already in the store is checked, not fetched again (an
installed model's pieces by size only); a fetch cut short resumes on the next run. Nothing is written under the tag until all four pieces check out; other weights
under the tag are then replaced, and the line says so. Ollama need not be running. No mirror: the registry only.

Usage:  python3 tools/private-mode/fetch_model.py
Out:    one last line, `ok …` or `note: …` (setup/setup-mac.sh's line forms); a `note:` line before a large download.
Exit:   0 = the measured model is in this Mac's store · 1 = it is not, and the line says why · 64 = bad usage.
"""
import errno
import hashlib
import http.client
import json
import os
import sys
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fuller_masking as F  # noqa: E402  the pin and the store's layout, one home each

REGISTRY = "https://registry.ollama.ai/v2/library/qwen3.5/blobs/"
# The measured build's pieces in its manifest's order, the config first: (media type, digest, size in bytes).
PIECES = (
    ("application/vnd.docker.container.image.v1+json",
     "sha256:be595b49fe22012bd1f5605ec14c7ffa58331783a88a4fd8c22e5fc8ec42cf9f", 475),
    ("application/vnd.ollama.image.model",
     "sha256:dec52a44569a2a25341c4e4d3fee25846eed4f6f0b936278e3a3c900bb99d37c", 6594462816),
    ("application/vnd.ollama.image.license",
     "sha256:7339fa418c9ad3e8e12e74ad0fd26a9cc4be8703f9c110728a992b193be85cb2", 11355),
    ("application/vnd.ollama.image.params",
     "sha256:9371364b27a52acac9d87f88bd93c9db1174d8d6ec57f6888925cdc1788871ff", 65))
MODEL, PIN = F.MODELS[0]
CHUNK = 1 << 20


class Refused(Exception):
    """The measured model was not installed; the message says why, in plain words."""


def manifest(pieces=PIECES):
    """The measured build's manifest, byte for byte as Ollama wrote it: compact JSON, keys in this order."""
    (cm, cd, cs), rest = pieces[0], pieces[1:]
    doc = {"schemaVersion": 2, "mediaType": "application/vnd.docker.distribution.manifest.v2+json",
           "config": {"mediaType": cm, "digest": cd, "size": cs},
           "layers": [{"mediaType": m, "digest": d, "size": s} for m, d, s in rest]}
    return json.dumps(doc, separators=(",", ":")).encode("ascii")


def is_piece(path, digest, size):
    """True when the file at `path` is the piece: its size first, then its sha256."""
    try:
        return os.path.getsize(path) == size and "sha256:" + F.R._sha256_file(path) == digest
    except OSError:
        return False


def fetch(digest, size, dest, base=REGISTRY, timeout=60):
    """One piece into `dest` by its digest, checked before it takes that name. A partial file a fetch cut short left
    beside it is resumed when the server can send the rest, else fetched again."""
    part = dest + "-partial"
    have = os.path.getsize(part) if os.path.isfile(part) else 0
    if have >= size:                      # a whole or overlong copy that never took its name: fetch it again
        have = 0
    req = urllib.request.Request(base + digest, headers={"Range": "bytes=%d-" % have} if have else {})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            if have and r.status != 206:  # the whole piece came back: start again
                have = 0
            with open(part, "ab" if have else "wb") as out:
                got = have
                for chunk in iter(lambda: r.read(CHUNK), b""):
                    got += len(chunk)
                    if got > size:
                        break
                    out.write(chunk)
        if got < size:                    # the connection closed early: the partial file stays for the next run
            raise OSError("cut short")
    except urllib.error.HTTPError as e:
        e.close()
        if e.code in (401, 403, 404, 410):
            raise Refused("Ollama's registry no longer serves one of its pieces") from None
        raise Refused("Ollama's registry answered %d; run this step again later" % e.code) from None
    except (OSError, http.client.HTTPException) as e:   # URLError, a timeout, a full disk, a broken reply
        if getattr(e, "errno", None) == errno.ENOSPC:
            raise Refused("this Mac's disk is full; the model needs about 6.6 GB") from None
        raise Refused("the download stopped; run this step again to resume it") from None
    if not is_piece(part, digest, size):
        os.remove(part)
        raise Refused("a piece Ollama's registry sent is not the measured one")
    os.replace(part, dest)


def install(base=REGISTRY, pieces=PIECES, pin=PIN):
    """The measured model into this Mac's store. Returns the `ok` line; raises Refused."""
    path = F.manifest_path(MODEL)
    blobs = os.path.join(F.model_store(), "blobs")
    blob = lambda d: os.path.join(blobs, d.replace(":", "-"))
    if F.OllamaClient().digest(MODEL) == pin and all(os.path.isfile(blob(d)) and os.path.getsize(blob(d)) == s
                                                     for _, d, s in pieces):   # sizes only: no 6.6 GB read
        return "ok      masking's model %s, the weights masking was measured with" % MODEL
    body = manifest(pieces)
    if hashlib.sha256(body).hexdigest() != pin:
        raise Refused("this copy of Tabularium's model list does not match its pin; get a fresh copy of the release")
    try:
        os.makedirs(blobs, exist_ok=True)
        todo = [(d, s) for _, d, s in pieces if not is_piece(blob(d), d, s)]
        if sum(s for _, s in todo) > 1e8:
            print("note: fetching masking's model %s from Ollama's registry, about %.1f GB"
                  % (MODEL, sum(s for _, s in todo) / 1e9), flush=True)
        for d, s in todo:
            fetch(d, s, blob(d), base)
        replaced = os.path.exists(path) and F.OllamaClient().digest(MODEL) != pin   # a repair replaces nothing
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = os.path.join(blobs, "tabularium-manifest-new")   # never in the manifests folder, where Ollama lists tags
        with open(tmp, "wb") as fh:
            fh.write(body)
        os.replace(tmp, path)
    except OSError as e:
        raise Refused("Ollama's model store could not be written (%s)" % (e.strerror or type(e).__name__)) from None
    return ("ok      masking's model %s, the weights masking was measured with%s"
            % (MODEL, "; it replaced other weights under that tag" if replaced else ""))


def main(argv):
    if argv:
        print("usage: python3 tools/private-mode/fetch_model.py", file=sys.stderr)
        return 64
    try:
        print(install())
    except Refused as e:
        print("note: masking's measured model was not installed: %s" % e)   # the setup check says what that leaves
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
