"""Does what speech-to-text heard match the word that was meant?

Used by tools/check_voice.py. Stretched sounds ("Raaaace!") and words
that sound the same ("right" for "write") count as a match.
"""
import difflib
import re

# Words that sound exactly like a spelling word, as speech-to-text may
# write them.
SOUNDS_LIKE = {
    "write": {"right", "rite"}, "piece": {"peace"}, "knot": {"not"},
    "weigh": {"way", "whey"}, "sleigh": {"slay"}, "witch": {"which"},
    "knight": {"night"}, "knew": {"new"}, "know": {"no"}, "flower": {"flour"},
    "whirl": {"whorl"}, "plane": {"plain"}, "wrap": {"rap"}, "wreath": {"wreathe"},
    "whip": {"wip"}, "herds": {"hurds", "heards"}, "lamp": set(), "shoe": {"shoo"},
    "wrist": set(), "wheat": set(), "whisk": {"wisk"}, "knee": {"nee"},
    "neighbor": {"neighbour"}, "gem": {"jem"}, "seize": {"sees", "seas"},
    "niece": set(), "thief": set(), "monkeys": {"monkies"}, "mask": {"masque"},
    "coat": {"cote"}, "crab": {"krab"}, "leaves": {"leavez"}, "camel": {"cammel"},
    "firm": {"ferm"}, "sign": {"sine"}, "comb": set(), "trophy": {"trophie"},
    "nose": {"knows", "noes"}, "sun": {"son"}, "said": {"sed"}, "flute": set(), "grew": {"grue"},
}


NUMBERS = {"1": "one", "2": "two", "3": "three", "4": "four", "5": "five",
           "6": "six", "7": "seven", "8": "eight", "9": "nine", "10": "ten"}


def _letters(s: str) -> str:
    s = re.sub(r"\d+", lambda m: NUMBERS.get(m.group(), m.group()), s.lower())
    return re.sub(r"[^a-z]", "", s)


def _squash(s: str) -> str:
    """Runs of the same letter as one: "raaaace" -> "race"."""
    return re.sub(r"(.)\1+", r"\1", s)


def heard_exactly(word: str, heard: str) -> bool:
    """Heard as the word itself (stretched sounds and sound-alikes
    allowed), not in pieces."""
    if re.search(r"\w[\s\-.,]+\w", heard.strip(" .,!?")):
        return False  # More than one piece.
    h, w = _squash(_letters(heard)), _squash(_letters(word))
    return bool(h) and (h == w or any(h == _squash(_letters(s)) for s in SOUNDS_LIKE.get(w, ())))


def heard_ok(word: str, heard: str) -> bool:
    h = _letters(heard)
    w = _letters(word)
    if not h:
        return False
    if h == w or _squash(h) == _squash(w):
        return True
    # Heard in pieces, like "Pick Nick" for "picnic": nearly the same
    # letters, and about as many (so a cut-off "Pick" doesn't count).
    hs, ws = _squash(h), _squash(w)
    if (h[0] == w[0] and len(hs) >= 0.8 * len(ws)
            and difflib.SequenceMatcher(None, hs, ws).ratio() >= 0.8):
        return True
    return any(_squash(h) == _squash(_letters(s)) for s in SOUNDS_LIKE.get(w, ()))


def stuttered(heard: str) -> bool:
    """A sound said again before the word, like "M-m-match" or
    "Re- re- write": a piece that the next piece starts with."""
    pieces = [_letters(p) for p in re.split(r"[\s\-,.]+", heard)]
    pieces = [p for p in pieces if p]
    return any(len(a) <= 3 and b.startswith(a) for a, b in zip(pieces, pieces[1:]))


def longest(word: str) -> float:
    """The longest a clip of [word] should be, in seconds: read slowly, a
    long word takes longer."""
    return max(3.0, 1.0 + 0.3 * len(word))
