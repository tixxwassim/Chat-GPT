#!/usr/bin/env python3
"""LAST STOP - character voice generator using Microsoft Edge TTS (the `edge-tts` package).

Reads tools/voice_script.csv (every spoken line: key, speaker, English text) and writes one natural
neural-voice MP3 per line to assets/voices/en/<line_key>.mp3. The game plays these files first
(scripts/story/dialogue.gd); lines without a file fall back to the phone's TTS, then to speech sounds.

    pip install edge-tts
    python3 tools/generate_voices.py            # generate / refresh missing or changed lines
    python3 tools/generate_voices.py --force    # regenerate everything
    python3 tools/generate_voices.py --list-voices

Needs internet (Edge TTS is an online service). The GitHub workflow runs it automatically before
exporting the APK, so the generated audio is packaged inside the game and plays offline.
A cache (tools/voice_cache.json) stores a hash of text+voice+delivery, so unchanged lines are skipped.
"""
import argparse
import asyncio
import csv
import hashlib
import json
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CSV_PATH = os.path.join(ROOT, "tools", "voice_script.csv")
OUT_DIR = os.path.join(ROOT, "assets", "voices", "en")
CACHE_PATH = os.path.join(ROOT, "tools", "voice_cache.json")

# speaker -> voice + delivery. Each character gets a clearly different voice.
VOICES = {
    "mother": {"voice": "en-US-JennyNeural", "rate": "-4%", "pitch": "+0Hz", "volume": "+0%"},      # Layla: warm, worried adult woman
    "adam":   {"voice": "en-US-AnaNeural", "rate": "+0%", "pitch": "+0Hz", "volume": "+0%"},        # Adam: a child (the Ana voice is a kid)
    "baker":  {"voice": "en-GB-ThomasNeural", "rate": "-3%", "pitch": "-2Hz", "volume": "+0%"},     # kind older man
    "old":    {"voice": "en-GB-LibbyNeural", "rate": "-14%", "pitch": "-8Hz", "volume": "+0%"},      # Mrs. Hanna: slow, elderly
    "shop":   {"voice": "en-US-ChristopherNeural", "rate": "-4%", "pitch": "-8Hz", "volume": "+0%"},# shopkeeper: low, uneasy
    "guest":  {"voice": "en-US-RogerNeural", "rate": "-20%", "pitch": "-28Hz", "volume": "-4%"},    # strange hotel guests: slow, hollow
    "thing":  {"voice": "en-US-RogerNeural", "rate": "-30%", "pitch": "-40Hz", "volume": "-4%"},
}
# per-line acting overrides (nervous, frightened, whispering...)
LINE_OVERRIDES = {
    "s_shop_3": {"rate": "+14%", "pitch": "+8Hz"},     # "N-no! No..."  panicked
    "s_shop_4": {"rate": "+8%", "pitch": "+4Hz"},
    "s_dark_1": {"rate": "+18%", "pitch": "+14Hz", "volume": "+20%"},   # scream
    "s_dark_3": {"rate": "-8%", "pitch": "-2Hz", "volume": "-10%"},
    "s_caught": {"rate": "+16%", "pitch": "+12Hz", "volume": "+20%"},
    "s_adam_1": {"rate": "-10%", "pitch": "+6Hz"},      # "Mama?" small and unsure
    "s_adam_2": {"rate": "+6%", "pitch": "+8Hz", "volume": "+10%"},
    "s_rev_1": {"rate": "-10%", "pitch": "-4Hz", "volume": "-6%"},
    "s_rev_3": {"rate": "-8%", "pitch": "-6Hz", "volume": "-4%"},
    "s_watch": {"rate": "-12%", "pitch": "-4Hz", "volume": "-12%"},     # whispered
    "s_gen_1": {"rate": "-10%", "pitch": "-3Hz", "volume": "-10%"},
}


def prepare(text: str) -> str:
    """Natural pacing: punctuation drives Edge TTS pauses."""
    t = text.replace("...", ", ").replace("  ", " ")
    return t.strip()


def digest(text, cfg):
    h = hashlib.sha1(("|".join([text, cfg["voice"], cfg["rate"], cfg["pitch"], cfg["volume"]])).encode("utf-8"))
    return h.hexdigest()


async def synth(edge_tts, text, cfg, path, retries=3):
    for attempt in range(retries):
        try:
            comm = edge_tts.Communicate(text, cfg["voice"], rate=cfg["rate"], pitch=cfg["pitch"], volume=cfg["volume"])
            await comm.save(path)
            if os.path.getsize(path) > 1000:
                return True
        except Exception as e:  # network / service hiccup
            print("  retry %d: %s" % (attempt + 1, e), flush=True)
        await asyncio.sleep(1.5 * (attempt + 1))
    return False


async def main(args):
    try:
        import edge_tts
    except ImportError:
        print("edge-tts is not installed: pip install edge-tts")
        return 2
    if args.list_voices:
        for v in await edge_tts.list_voices():
            if v["Locale"].startswith("en-"):
                print(v["ShortName"], v["Gender"])
        return 0
    os.makedirs(OUT_DIR, exist_ok=True)
    cache = json.load(open(CACHE_PATH)) if os.path.exists(CACHE_PATH) else {}
    rows = [r for r in csv.DictReader(open(CSV_PATH, encoding="utf-8-sig")) if r["language"] == "en"]
    ok = fail = skipped = 0
    for r in rows:
        key, speaker = r["line_key"], r["speaker"]
        cfg = dict(VOICES.get(speaker, VOICES["mother"]))
        cfg.update(LINE_OVERRIDES.get(key, {}))
        text = prepare(r["text"])
        path = os.path.join(OUT_DIR, key + ".mp3")
        d = digest(text, cfg)
        if not args.force and cache.get(key) == d and os.path.exists(path):
            skipped += 1
            continue
        print("%-14s %-8s %s" % (key, speaker, text[:60]), flush=True)
        if await synth(edge_tts, text, cfg, path):
            cache[key] = d
            ok += 1
        else:
            fail += 1
            print("  FAILED (the game will use its fallback voice for this line)")
    json.dump(cache, open(CACHE_PATH, "w"), indent=1)
    print("voices: %d generated, %d cached, %d failed" % (ok, skipped, fail))
    return 1 if (fail and args.strict) else 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--strict", action="store_true", help="exit with an error if any line failed")
    ap.add_argument("--list-voices", action="store_true")
    sys.exit(asyncio.run(main(ap.parse_args())))
