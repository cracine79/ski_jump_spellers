# Prompt for making new spelling words

Paste the prompt below into an AI chat to get new words for Ski Jump
Spellers. Change the list of words, or ask for a spelling pattern, in the
first line. Before adding the results to `lib/data/sample_words.dart`,
check them yourself. The tests in `test/sample_words_test.dart` will also
catch most format mistakes.

---

Make spelling puzzles for a skiing game for kids aged 7–11, for these
words: [WORDS, or "10 words practising PATTERN"].

Reply with a JSON array only. Each item looks like this:

```json
{
  "word": "write",
  "definition": "To put letters and words on paper or a screen.",
  "phonetic": "/raɪt/",
  "sentence": "Please write your name at the top of the page.",
  "game": {
    "display": "_ite",
    "missing": "wr",
    "options": ["wr", "r", "whr"],
    "pattern": "silent_letter",
    "difficulty": 2
  }
}
```

Rules:

1. **display** is the word with ONE underscore `_` where the gap is, however
   many letters are missing ("_ite", "ma_", "f_rm"). Putting `missing` in
   place of the `_` must spell the word exactly.
2. **missing** is the correct letters for the gap: the tricky spelling
   the puzzle is about (e.g. "wr", "tch", "ou", "igh", or a single vowel).
3. **options** has exactly 3 different items: `missing` first, then 2 wrong
   options. Wrong options can be shorter or longer than the answer.
4. Wrong options must be mistakes kids really make when spelling the word
   by sound (e.g. "ch" for "tch", "ow" for "ou", "er" for "ir").
5. If `missing` contains "wh", one of the wrong options must be "w".
6. Avoid wrong options that spell a real word sounding the same as the
   answer (like "rite" for "write"). If you can't avoid one, add a field
   `"soundAlike": "rite"` to that word so it can be reviewed.
7. **pattern** is one of the patterns listed in
   `lib/data/word_categories.dart` (e.g. short_vowel, vowel_team, oi_oy,
   soft_c_g, le_ending, plural). Each pattern belongs to one category.
8. **difficulty**: 1 (short, common words; one wrong option may be clearly
   wrong), 2 (typical for ages 8–9), 3 (longer or trickier words).
9. **sentence**: short, friendly and clear for a 7-year-old, using the word
   exactly once. Winter and outdoor themes are welcome. Nothing scary.
10. **definition**: one short sentence a child understands.
11. **phonetic**: IPA between slashes.
