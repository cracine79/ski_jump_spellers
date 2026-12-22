"""Records the game's voice clips with Google's Gemini voices.

NOT part of the app: run it on your computer whenever the words, the
sentences or the hype lines change. Only clips that are missing or out of
date are recorded, so adding 20 words only records those 20.

  Input:   the built-in words and hype lines (via tools/export_speech.dart)
  Output:  assets/audio/voice/<voice>/   one small .m4a per clip, plus
                                         manifest.json (which clip says what)
           build/voice_review/index.html  a page to listen to every clip

Run from the project root. Needs ffmpeg and the Google Cloud CLI, signed
in once with `gcloud auth application-default login` (and a quota project
set with `gcloud auth application-default set-quota-project PROJECT_ID`):
  python3 tools/build_voice.py                      # every voice, everything
  python3 tools/build_voice.py --only whale,gnome   # just these words
  python3 tools/build_voice.py --redo whale         # record these again
  python3 tools/build_voice.py --route studio --rpm 3   # AI Studio key instead

What it records, for each voice:
  - each hype line up to the spelling word, said excitedly
    ("Gnarly jump coming up! Spell...")
  - each word on its own, clearly and with emphasis ("Whale!"), louder
    than the rest
  - each word's sentence, warmly and clearly
The game plays a hype clip, a short pause, then the word clip.

Every clip is trimmed of silence at both ends and set to the same
loudness (words a little louder), so nothing jumps out or gets lost.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import html
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "audio" / "voice"
REVIEW = ROOT / "build" / "voice_review"

# The voices, by the folder name the app uses: Gemini voice name.
VOICES = {"aoede": "Aoede", "rasalgethi": "Rasalgethi"}

MODEL = "gemini-2.5-flash-tts"
ROUTES = {
    # Google Cloud Text-to-Speech, signed in with the gcloud CLI: billed to
    # the quota project (and its free-trial credit, if it has one).
    "gcloud": "https://texttospeech.googleapis.com/v1/text:synthesize",
    # Google AI Studio, with the key in GEMINI_API_KEY (needs AI Studio
    # credit; the free tier allows only a few requests a minute).
    "studio": f"https://generativelanguage.googleapis.com/v1beta/models/{MODEL.replace('-tts', '-preview-tts')}:generateContent",
}

# How each kind of clip is said. Change STYLE when changing these, so every
# clip is recorded again in the new style.
STYLE = 1
PROMPTS = {
    "hype": "Read the following line aloud. Say it excitedly and with lots of "
    "enthusiasm, like a cheerful sports announcer cheering on a kid.",
    # Not "slowly": read slowly, the voice broke words into syllables
    # ("re-in-deer") or spelled them out ("L A M P"), which gives the
    # answer away. (Changed without bumping STYLE: the word clips were
    # checked and fixed with tools/check_voice.py instead.)
    "word": "Say the following word once, at a natural speed, as one smooth "
    "word. Say it clearly and with strong emphasis, like a teacher giving a "
    "spelling word.",
    "shout": "Read the following line aloud, only once. Shout it with huge "
    "excitement, like a cheerful sports announcer when a kid lands an amazing "
    "jump.",
    "line": "Read the following sentence aloud in a warm, friendly, clear voice, "
    "at a calm pace for a 7-year-old. Give the word \"{word}\" a little extra "
    "stress.",
}

# Loudness (LUFS): words are louder than everything else.
LOUDNESS = {"hype": -18, "shout": -16, "word": -14, "line": -18}

# The longest a clip should be once trimmed, in seconds. Longer usually
# means the voice added words or read the instructions: record it again.
def too_long(kind: str, text: str, seconds: float) -> bool:
    if kind == "word":
        return seconds > 2.5
    if kind == "shout":  # Short lines: said twice, they're much longer.
        return seconds > 0.8 + len(text) * 0.09
    return seconds > 2.5 + len(text) * 0.11


class VoiceError(Exception):
    pass


# ── What to record ──────────────────────────────────────────────────────

def speech() -> dict:
    """Everything the game says, from tools/export_speech.dart."""
    result = subprocess.run(
        ["dart", "run", "tools/export_speech.dart"],
        cwd=ROOT, capture_output=True, text=True,
    )
    if result.returncode != 0:
        raise VoiceError(f"export_speech.dart failed:\n{result.stderr}")
    return json.loads(result.stdout[result.stdout.index("{"):])


def short_hash(*parts: str) -> str:
    return hashlib.sha1("|".join([str(STYLE), *parts]).encode()).hexdigest()[:6]


def slug(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")[:24]


def clips_for(data: dict) -> list[dict]:
    """Every clip to have, with the file it's saved as. A file's name holds
    a hash of what it says (and the style), so a changed sentence gets a
    new file and is recorded again."""
    clips = []
    for template in data["hype"]:
        if not template.endswith("{word}!") or template.count("{word}") != 1:
            raise VoiceError(f'hype line must end with "{{word}}!": {template}')
        said = template[: -len("{word}!")].rstrip() + "..."
        clips.append({
            "kind": "hype", "key": template, "text": said, "word": None,
            "file": f"h_{slug(said)}_{short_hash('hype', said)}.m4a",
        })
    for said in data.get("shouts", []):
        clips.append({
            "kind": "shout", "key": said, "text": said, "word": None,
            "file": f"x_{slug(said)}_{short_hash('shout', said)}.m4a",
        })
    for w in data["words"]:
        word = w["word"]
        clips.append({
            "kind": "word", "key": word, "text": f"{word.capitalize()}!", "word": word,
            "file": f"w_{word}_{short_hash('word', word)}.m4a",
        })
        if w["sentence"].strip():
            clips.append({
                "kind": "line", "key": w["sentence"], "text": w["sentence"], "word": word,
                "file": f"s_{word}_{short_hash('line', w['sentence'])}.m4a",
            })
    return clips


# ── Recording ───────────────────────────────────────────────────────────

class Recorder:
    def __init__(self, route: str, rpm: int | None):
        self.route = route
        self.url = ROUTES[route]
        self.gap = 60 / rpm if rpm else 0
        self.last = 0.0
        self._token = ("", 0.0)
        if route == "studio":
            self.key = os.environ.get("GEMINI_API_KEY")
            if not self.key:
                raise VoiceError("GEMINI_API_KEY isn't set (see ~/.zshrc).")
        else:
            self.project = quota_project()
            self.token()  # Fail now, not halfway through, if not signed in.

    def token(self) -> str:
        """A Google Cloud access token (they last an hour: renewed often)."""
        value, made = self._token
        if not value or time.time() - made > 20 * 60:
            result = subprocess.run(
                ["gcloud", "auth", "application-default", "print-access-token"],
                capture_output=True, text=True,
            )
            if result.returncode != 0 or not result.stdout.strip():
                raise VoiceError(
                    "not signed in to Google Cloud: run\n"
                    "  gcloud auth application-default login"
                )
            self._token = (result.stdout.strip(), time.time())
        return self._token[0]

    def request(self, voice: str, prompt: str, text: str) -> urllib.request.Request:
        if self.route == "studio":
            body = {
                "contents": [{"role": "user", "parts": [{"text": f"{prompt}\n\n{text}"}]}],
                "generationConfig": {
                    "responseModalities": ["AUDIO"],
                    "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": voice}}},
                },
            }
            headers = {"x-goog-api-key": self.key}
        else:
            body = {
                "input": {"prompt": prompt, "text": text},
                "voice": {"languageCode": "en-US", "name": voice, "modelName": MODEL},
                "audioConfig": {"audioEncoding": "LINEAR16", "sampleRateHertz": 24000},
            }
            headers = {"Authorization": f"Bearer {self.token()}", "x-goog-user-project": self.project}
        return urllib.request.Request(
            self.url, data=json.dumps(body).encode(),
            headers={"Content-Type": "application/json", **headers},
        )

    def record(self, voice: str, prompt: str, text: str) -> bytes:
        """A WAV of [voice] saying [text] (or raw 24 kHz 16-bit mono audio
        from AI Studio: ffmpeg is told which in [input_args])."""
        for attempt in range(8):
            wait = self.gap - (time.time() - self.last)
            if wait > 0:
                time.sleep(wait)
            self.last = time.time()
            try:
                with urllib.request.urlopen(self.request(voice, prompt, text), timeout=90) as response:
                    reply = json.load(response)
                if self.route == "studio":
                    part = reply["candidates"][0]["content"]["parts"][0]
                    return base64.b64decode(part["inlineData"]["data"])
                return base64.b64decode(reply["audioContent"])
            except urllib.error.HTTPError as e:
                detail = e.read().decode(errors="replace")
                if e.code == 429 or e.code >= 500:
                    delay = 20 * (attempt + 1)
                    print(f"    busy ({e.code}), waiting {delay}s...", flush=True)
                    time.sleep(delay)
                    continue
                try:
                    detail = json.loads(detail)["error"]["message"]
                except (ValueError, KeyError):
                    pass
                raise VoiceError(f"Google said {e.code}: {detail[:300]}") from None
            except (KeyError, IndexError):
                time.sleep(5)  # No audio came back: try again.
            except (urllib.error.URLError, TimeoutError):
                time.sleep(10)
        raise VoiceError("gave up after several tries")

    @property
    def input_args(self) -> list[str]:
        """How ffmpeg should read what [record] returns."""
        return ["-f", "s16le", "-ar", "24000", "-ac", "1"] if self.route == "studio" else []


def quota_project() -> str:
    """The Google Cloud project billed for recording: the gcloud sign-in's
    quota project."""
    path = Path.home() / ".config" / "gcloud" / "application_default_credentials.json"
    try:
        project = json.loads(path.read_text()).get("quota_project_id")
    except (OSError, ValueError):
        project = None
    if not project:
        raise VoiceError(
            "no Google Cloud project to bill: sign in with\n"
            "  gcloud auth application-default login\n"
            "then run\n"
            "  gcloud auth application-default set-quota-project PROJECT_ID"
        )
    return project


def ffmpeg(*args: str, data: bytes | None = None) -> None:
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", *args], input=data, check=True)


def seconds(path: Path) -> float:
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)],
        capture_output=True, text=True,
    ).stdout.strip()
    return float(out or 0)


TRIM = (
    "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.04,"
    "areverse,"
    "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.08,"
    "areverse"
)


# A pause at least this long (seconds) ends the first thing said. Shorter
# pauses are left alone: read slowly, a word can pause between its
# syllables ("un... happy"), and cutting there kept only "un".
PAUSE = 0.6


def first_utterance(path: Path) -> None:
    """Keeps only the first thing said in [path]: cuts at the first long
    pause. Asked for one word, the voice sometimes says it twice ("Jump!
    ... jump."), and the word must be said exactly once. (tools/
    check_voice.py then listens to make sure the whole word is there.)"""
    out = subprocess.run(
        ["ffmpeg", "-i", str(path), "-af", f"silencedetect=noise=-35dB:d={PAUSE}", "-f", "null", "-"],
        capture_output=True, text=True,
    ).stderr
    starts = [float(s) for s in re.findall(r"silence_start: ([0-9.]+)", out)]
    cut = next((s for s in starts if s > 0.3), None)
    if cut is None:
        return
    tmp = path.with_suffix(".cut.m4a")
    ffmpeg("-i", str(path), "-t", f"{cut + 0.05:.3f}", "-af", "afade=t=out:st="
           f"{max(0.0, cut - 0.03):.3f}:d=0.08", "-c:a", "aac", "-b:a", "48k", "-ac", "1", str(tmp))
    tmp.replace(path)


def make_clip(recorder: Recorder, voice: str, clip: dict, folder: Path) -> tuple[float, bool]:
    """Records [clip] into [folder]. Returns its length and whether it
    still looked too long after a few tries (so it should be checked)."""
    prompt = PROMPTS[clip["kind"]].format(word=clip["word"] or "")
    best: tuple[float, bytes] | None = None
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "clip.m4a"
        for _ in range(3):
            pcm = recorder.record(voice, prompt, clip["text"])
            ffmpeg(
                *recorder.input_args, "-i", "-",
                "-af", f"{TRIM},loudnorm=I={LOUDNESS[clip['kind']]}:TP=-1,aresample=24000",
                "-c:a", "aac", "-b:a", "48k", "-ac", "1", str(out),
                data=pcm,
            )
            if clip["kind"] in ("word", "shout"):
                first_utterance(out)  # Said twice? Keep the first.
            length = seconds(out)
            if best is None or length < best[0]:
                best = (length, out.read_bytes())
            if not too_long(clip["kind"], clip["text"], length):
                break
        (folder / clip["file"]).write_bytes(best[1])
    return best[0], too_long(clip["kind"], clip["text"], best[0])


# ── Main ────────────────────────────────────────────────────────────────

def build(voices: list[str], route: str, rpm: int | None, workers: int,
          only: set[str], redo: set[str]) -> None:
    clips = clips_for(speech())
    recorder = Recorder(route, rpm)
    for name in voices:
        folder = OUT / name
        folder.mkdir(parents=True, exist_ok=True)
        manifest_path = folder / "manifest.json"
        old = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
        flagged = set(old.get("check", []))

        def wanted(c: dict) -> bool:
            return not only or c["kind"] in ("hype", "shout") or c["word"] in only

        def needed(c: dict) -> bool:
            return wanted(c) and (c["word"] in redo or not (folder / c["file"]).exists())

        todo = [c for c in clips if needed(c)]
        print(f"{name}: {len(todo)} clips to record", flush=True)

        def work(c: dict) -> None:
            length, suspicious = make_clip(recorder, VOICES[name], c, folder)
            (flagged.add if suspicious else flagged.discard)(c["file"])
            note = "  <- check this one" if suspicious else ""
            print(f"  {c['kind']:4} {c['text'][:50]:50} {length:4.1f}s{note}", flush=True)

        try:
            with ThreadPoolExecutor(max_workers=1 if rpm else workers) as pool:
                for _ in pool.map(work, todo):
                    pass
        finally:
            # Save what's done so far, even if something went wrong.
            write_manifest(folder, clips, flagged)


def write_manifest(folder: Path, clips: list[dict], flagged: set[str]) -> None:
    """Writes manifest.json (only clips that exist) and removes clips that
    are no longer used."""
    have = {c["file"] for c in clips if (folder / c["file"]).exists()}
    manifest = {
        "hype": {c["key"]: c["file"] for c in clips if c["kind"] == "hype" and c["file"] in have},
        "words": {c["key"]: c["file"] for c in clips if c["kind"] == "word" and c["file"] in have},
        # Sentences and shouts: whole lines, looked up by what's said.
        "lines": {c["key"]: c["file"] for c in clips if c["kind"] in ("line", "shout") and c["file"] in have},
        "check": sorted(flagged & have),
    }
    (folder / "manifest.json").write_text(json.dumps(manifest, indent=1, ensure_ascii=False) + "\n")
    used = {c["file"] for c in clips}
    for f in folder.glob("*.m4a"):
        if f.name not in used:
            f.unlink()
    print(f"  {folder.name}: {len(have)} of {len(clips)} clips ready")


def recut(voices: list[str]) -> None:
    """Runs [first_utterance] on every word clip already recorded, and
    updates which clips still look too long."""
    clips = clips_for(speech())
    for name in voices:
        folder = OUT / name
        path = folder / "manifest.json"
        flagged = set(json.loads(path.read_text()).get("check", [])) if path.exists() else set()
        fixed = 0
        for c in clips:
            f = folder / c["file"]
            if c["kind"] != "word" or not f.exists():
                continue
            before = seconds(f)
            first_utterance(f)
            after = seconds(f)
            fixed += after < before - 0.05
            (flagged.add if too_long("word", c["text"], after) else flagged.discard)(c["file"])
        write_manifest(folder, clips, flagged)
        print(f"  {name}: {fixed} word clips cut down to one word")


def review_page(voices: list[str]) -> Path:
    """A page to listen to every clip, side by side for each voice."""
    data = speech()
    clips = clips_for(data)
    manifests = {}
    for v in voices:
        path = OUT / v / "manifest.json"
        manifests[v] = json.loads(path.read_text()) if path.exists() else {}

    def cell(v: str, c: dict | None) -> str:
        if c is None:
            return "<td></td>"
        if not (OUT / v / c["file"]).exists():
            return '<td class="missing">not recorded</td>'
        warn = ' class="check"' if c["file"] in manifests[v].get("check", []) else ""
        src = f"../../assets/audio/voice/{v}/{c['file']}"
        return f'<td{warn}><audio controls preload="none" src="{src}"></audio></td>'

    by_word: dict[str, dict] = {}
    for c in clips:
        if c["word"]:
            by_word.setdefault(c["word"], {})[c["kind"]] = c
    head = "".join(f"<th>{v.capitalize()}: word</th><th>{v.capitalize()}: sentence</th>" for v in voices)
    rows = [
        f'<tr><th>{html.escape(c["text"])}</th>' + "".join(cell(v, c) + "<td></td>" for v in voices) + "</tr>"
        for c in clips if c["kind"] in ("hype", "shout")
    ]
    for word, kinds in by_word.items():
        rows.append(
            f'<tr><th><label><input type="checkbox" value="{word}"> {word}</label></th>'
            + "".join(cell(v, kinds.get("word")) + cell(v, kinds.get("line")) for v in voices)
            + "</tr>"
        )
    REVIEW.mkdir(parents=True, exist_ok=True)
    page = REVIEW / "index.html"
    page.write_text(f"""<!DOCTYPE html><html><head><meta charset="utf-8"><title>Voice clips</title>
<style>body{{font-family:-apple-system,sans-serif;margin:20px;background:#f4f6fb}}
table{{border-collapse:collapse;background:#fff}}td,th{{border:1px solid #dde;padding:4px 6px;text-align:left;font-size:13px}}
thead th{{background:#2b3a67;color:#fff;position:sticky;top:0}}audio{{width:170px;height:30px}}
td.check{{background:#fff3c4}}td.missing{{color:#b33}}#bar{{position:sticky;top:0;background:#f4f6fb;padding:8px 0}}</style></head><body>
<h1>Voice clips</h1><p>Yellow cells looked longer than expected: give them a listen. Tick any word
that sounds wrong, then press the button and paste the list to Claude.</p>
<div id="bar"><button onclick="copyList()">Copy ticked words</button> <span id="out"></span></div>
<table><thead><tr><th>Line</th>{head}</tr></thead><tbody>{''.join(rows)}</tbody></table>
<script>function copyList(){{const w=[...document.querySelectorAll('input:checked')].map(i=>i.value).join(',');
navigator.clipboard.writeText(w);document.getElementById('out').textContent=w?'Copied: '+w:'Nothing ticked';}}</script>
</body></html>""")
    return page


def main() -> None:
    p = argparse.ArgumentParser(description="Record the game's voice clips.")
    p.add_argument("--voices", default=",".join(VOICES), help="e.g. aoede,rasalgethi")
    p.add_argument("--route", choices=ROUTES, default="gcloud")
    p.add_argument("--rpm", type=int, help="most requests a minute (3 on the free tier)")
    p.add_argument("--workers", type=int, default=4, help="clips recorded at once")
    p.add_argument("--only", default="", help="only these words (comma-separated)")
    p.add_argument("--redo", default="", help="record these words again")
    p.add_argument("--review", action="store_true", help="only make the review page")
    p.add_argument("--recut", action="store_true",
                   help="cut word clips already recorded down to the first time the word is said")
    a = p.parse_args()
    voices = [v for v in a.voices.split(",") if v]
    for v in voices:
        if v not in VOICES:
            sys.exit(f"Unknown voice {v}: use {', '.join(VOICES)}")
    words = lambda s: {w.strip().lower() for w in s.split(",") if w.strip()}
    try:
        if a.recut:
            recut(voices)
        elif not a.review:
            build(voices, a.route, a.rpm, a.workers, words(a.only) | words(a.redo), words(a.redo))
        print(f"\nListen: {review_page(voices)}")
    except VoiceError as e:
        sys.exit(f"\nSTOPPED: {e}")


if __name__ == "__main__":
    main()
