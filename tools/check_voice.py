"""Listens to the recorded word clips with speech-to-text, to catch a word
that's cut off ("un" for "unhappy") or wrong, and records bad ones again.

Needs faster-whisper in tools/.venv:

  tools/.venv/bin/pip install faster-whisper

Check every word clip (a few minutes a voice):

  tools/.venv/bin/python tools/check_voice.py scan

Record the bad ones again, listening to each take until one says the
whole word:

  tools/.venv/bin/python tools/check_voice.py fix
  tools/.venv/bin/python tools/check_voice.py fix --voices aoede --words log,thief

Results are saved in build/voice_check/.
"""
import argparse
import difflib
import json
import subprocess
import sys
import threading
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_voice as bv  # noqa: E402
from voice_match import heard_exactly, heard_ok, longest, stuttered  # noqa: E402

RESULTS = bv.ROOT / "build" / "voice_check"
SCAN = RESULTS / "scan.json"

# Takes recorded for a word before settling on the best one heard.
MAX_TAKES = 10



class Ears:
    """Speech-to-text, one clip at a time."""

    def __init__(self) -> None:
        from faster_whisper import WhisperModel
        try:
            self.model = WhisperModel("small.en", device="mps", compute_type="float16")
        except Exception:  # No Apple GPU: slower, but works.
            self.model = WhisperModel("small.en", device="cpu", compute_type="int8")
        self.lock = threading.Lock()

    def words(self, path: Path) -> list[tuple[str, float, float]]:
        """What's said in [path]: each word with when it starts and ends."""
        pcm = subprocess.run(
            ["ffmpeg", "-loglevel", "error", "-i", str(path), "-ac", "1", "-ar", "16000",
             "-f", "s16le", "-"],
            capture_output=True, check=True,
        ).stdout
        audio = np.frombuffer(pcm, np.int16).astype(np.float32) / 32768
        with self.lock:
            segments, _ = self.model.transcribe(
                audio, beam_size=5, word_timestamps=True, language="en")
            return [(w.word.strip(), w.start, w.end) for s in segments for w in s.words]


def heard(words: list[tuple[str, float, float]]) -> str:
    return " ".join(w for w, _, _ in words)


def word_clips(voice: str) -> dict[str, str]:
    """Each word's clip file, from the voice's manifest."""
    return json.loads((bv.OUT / voice / "manifest.json").read_text())["words"]


# ── Scan ────────────────────────────────────────────────────────────────

def scan(voices: list[str], ears: Ears) -> None:
    results = json.loads(SCAN.read_text()) if SCAN.exists() else {}
    for voice in voices:
        rows = []
        for word, file in word_clips(voice).items():
            path = bv.OUT / voice / file
            said = heard(ears.words(path))
            rows.append({"word": word, "heard": said, "secs": round(bv.seconds(path), 2),
                         "ok": heard_ok(word, said) and not stuttered(said)})
        results[voice] = rows
        bad = [r for r in rows if not r["ok"]]
        print(f"{voice}: {len(bad)} of {len(rows)} word clips don't sound right")
        for r in bad:
            print(f"  {r['word']:14} heard {r['heard']!r}")
    RESULTS.mkdir(parents=True, exist_ok=True)
    SCAN.write_text(json.dumps(results, indent=1) + "\n")


# ── Fix ─────────────────────────────────────────────────────────────────

def cut_after(path: Path, seconds: float) -> None:
    tmp = path.with_suffix(".cut.m4a")
    bv.ffmpeg("-i", str(path), "-t", f"{seconds:.3f}", "-af",
              f"afade=t=out:st={max(0.0, seconds - 0.06):.3f}:d=0.06",
              "-c:a", "aac", "-b:a", "48k", "-ac", "1", str(tmp))
    tmp.replace(path)


def take(recorder: bv.Recorder, ears: Ears, voice: str, word: str, text: str,
         out: Path) -> tuple[bool, str, float]:
    """Records [word] once into [out]. If the voice says more after the
    word (like saying it twice), that's cut off. Returns whether the whole
    word is heard, what was heard, and the clip's length."""
    pcm = recorder.record(bv.VOICES[voice], bv.PROMPTS["word"], text)
    bv.ffmpeg(*recorder.input_args, "-i", "-", "-af",
              f"{bv.TRIM},loudnorm=I={bv.LOUDNESS['word']}:TP=-1,aresample=24000",
              "-c:a", "aac", "-b:a", "48k", "-ac", "1", str(out), data=pcm)
    words = ears.words(out)
    for k in range(1, len(words)):  # The word, then more: keep just the word.
        if heard_ok(word, heard(words[:k])):
            end, next_start = words[k - 1][2], words[k][1]
            cut_after(out, min(end + 0.15, (end + next_start) / 2))
            words = words[:k]
            break
    said = heard(words)
    return heard_ok(word, said) and not stuttered(said), said, bv.seconds(out)


def fix_word(recorder: bv.Recorder, ears: Ears, voice: str, word: str, file: str,
             strict: bool = False) -> dict:
    folder = bv.OUT / voice
    tries = folder / f".try_{word}"
    tries.mkdir(exist_ok=True)
    best = None
    try:
        for n in range(MAX_TAKES):
            # Half the takes say "Word!", half "Word." (a different reading).
            text = f"{word.capitalize()}{'!' if n % 2 == 0 else '.'}"
            out = tries / f"{n}.m4a"
            heard_right, said, length = take(recorder, ears, voice, word, text, out)
            if strict:
                heard_right = heard_exactly(word, said)
            short = length <= longest(word)
            # Best: heard right and short; then heard right (shortest);
            # then the closest to the word.
            score = (heard_right and short, heard_right,
                     0 if heard_right else
                     difflib.SequenceMatcher(None, said.lower(), word).ratio(), -length)
            if best is None or score > best[0]:
                best = (score, out, said, length)
            if heard_right and short:
                break
        (score, out, said, length) = best
        (folder / file).write_bytes(out.read_bytes())
        return {"word": word, "ok": score[0], "heard": said, "secs": round(length, 2),
                "takes": n + 1}
    finally:
        for f in tries.glob("*"):
            f.unlink()
        tries.rmdir()


def fix(voices: list[str], words: set[str] | None, ears: Ears, workers: int,
        strict: bool = False) -> None:
    if words is None and not SCAN.exists():
        sys.exit("No scan yet: run  check_voice.py scan  first (or name --words).")
    scanned = json.loads(SCAN.read_text()) if SCAN.exists() else {}
    recorder = bv.Recorder("gcloud", None)
    for voice in voices:
        clips = word_clips(voice)
        if strict and words is None:
            todo = [r["word"] for r in scanned.get(voice, [])
                    if not heard_exactly(r["word"], r["heard"])]
        elif words is None:
            todo = [r["word"] for r in scanned.get(voice, [])
                    if not r.get("ok", heard_ok(r["word"], r["heard"]))
                    or stuttered(r["heard"])]
        else:
            todo = [w for w in clips if w in words]
        print(f"{voice}: recording {len(todo)} words again", flush=True)

        def work(word: str) -> dict:
            r = fix_word(recorder, ears, voice, word, clips[word], strict)
            mark = "ok " if r["ok"] else "?? "
            print(f"  {mark}{word:14} heard {r['heard']!r:28} {r['secs']:.1f}s "
                  f"({r['takes']} takes)", flush=True)
            return r

        with ThreadPoolExecutor(max_workers=workers) as pool:
            done = list(pool.map(work, todo))

        # Words no take got right are listed for a person to check.
        manifest_path = bv.OUT / voice / "manifest.json"
        manifest = json.loads(manifest_path.read_text())
        check = set(manifest.get("check", []))
        for r in done:
            (check.discard if r["ok"] else check.add)(clips[r["word"]])
        manifest["check"] = sorted(check)
        manifest_path.write_text(json.dumps(manifest, indent=1, ensure_ascii=False) + "\n")

        # Update the scan with what's heard now.
        rows = {r["word"]: r for r in scanned.get(voice, [])}
        for r in done:
            rows[r["word"]] = {"word": r["word"], "heard": r["heard"], "secs": r["secs"],
                               "ok": r["ok"]}
        scanned[voice] = list(rows.values())
        RESULTS.mkdir(parents=True, exist_ok=True)
        SCAN.write_text(json.dumps(scanned, indent=1) + "\n")
        good = sum(r["ok"] for r in done)
        print(f"{voice}: {good} of {len(done)} now sound right; "
              f"{len(done) - good} kept as the best take, to listen to", flush=True)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("mode", choices=["scan", "fix"])
    p.add_argument("--voices", default=",".join(bv.VOICES))
    p.add_argument("--words", help="only these words (comma-separated)")
    p.add_argument("--workers", type=int, default=4)
    p.add_argument("--strict", action="store_true",
                   help="keep only a take heard as one clean word (not in pieces)")
    a = p.parse_args()
    voices = a.voices.split(",")
    ears = Ears()
    if a.mode == "scan":
        scan(voices, ears)
    else:
        fix(voices, set(a.words.split(",")) if a.words else None, ears, a.workers, a.strict)


if __name__ == "__main__":
    main()
