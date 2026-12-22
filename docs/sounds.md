# Sounds

Every sound in the game, and where it came from. Generated sounds are
made by scripts in `tool/` (plain Python, run from the project root).
Downloaded sounds must be **CC0** (public domain: free to use with no
credit required). Note each one's page below when you add it.

## Generated

| File | What it's for | Made by |
|---|---|---|
| whoosh.wav | rising whoosh as a jump is announced | tool/generate_whoosh.py |
| swoosh.wav | changing lanes | tool/generate_game_sounds.py |
| takeoff.wav | leaving the ramp | tool/generate_game_sounds.py |
| sparkle.wav | right answer (with cheer_short) | tool/generate_game_sounds.py |
| cheer_short.wav | right answer: a quick "yay" | tool/generate_game_sounds.py (from cheer.wav) |
| cheer.wav | crossing the finish line | tool/generate_cheer.py |
| fanfare.wav | unlocking a character; finishing after the bonus jump | tool/generate_game_sounds.py |
| firework.wav | fireworks after the bonus jump trick | tool/generate_firework.py |
| bonk.wav | bumping an obstacle; wipeouts | tool/generate_bonk.py |
| poof.wav, bounce.wav, boing.wav, rustle.wav, swish.wav | hazard landings (poof also on wipeouts) | tool/generate_hazard_sounds.py |
| chime_0 … chime_7.wav | picking up snowflakes | tool/generate_chimes.py |
| tap.wav | pressing a button | tool/generate_tap.py |

## Downloaded (CC0)

Put downloads in `assets/audio/incoming/`, named `husky`, `penguin`,
`moose`, `bear`, `yeti` or `theme` (any format), then run
`zsh tool/import_sounds.sh`. It converts them to .m4a, evens out the
loudness and puts them in place. Until a file is there, the game simply
stays quiet for that sound.

| File | What it's for | Source (page and author) |
|---|---|---|
| animals/husky.m4a | Flurry the Husky: a howl (3 s from 4.3 s in) | [dog howling](https://freesound.org/s/115357/) by simcotter, CC0 |
| animals/penguin.m4a | Pip the Penguin: a squeak | [Penguin Squeak](https://freesound.org/s/705839/) by Breviceps, CC0 |
| animals/moose.m4a | Maple the Moose: a bellow | generated: tool/generate_game_sounds.py writes incoming/moose.wav (no CC0 moose call found) |
| animals/bear.m4a | Bobble Bear: a growl | [Growl](https://freesound.org/s/771873/) by Cromell, CC0 |
| animals/yeti.m4a | Yuki the Yeti: a roar, then a giggle | [Monster Short Roar](https://freesound.org/s/132874/) by ecfike + [giggle4](https://freesound.org/s/235165/) by Reitanna, both CC0 |
| music/theme.m4a | background music (loops) | [Flowerbed Fields Loop](https://opengameart.org/content/flowerbed-fields-loop) by Zane Little Music on OpenGameArt. CC0 (public domain), page checked 2026-12-20 |

Downloads with Freesound-style names were copied to the names above
before importing (the husky howl trimmed to start at 4.3 s, the yeti's
roar and giggle joined with a short pause, using ffmpeg).

## Where to find CC0 sounds

- **Freesound** (freesound.org): huge, best for the animal calls. Needs a
  free account to download. In the search results, set the license filter
  to "Creative Commons 0". Other licences there need credit, so check.
- **OpenGameArt** (opengameart.org): music and effects made for games.
  Each page shows its licence: pick CC0 ones.
- **Kenney** (kenney.nl/assets): everything is CC0, no account needed
  (game effects and jingles, no animals).

Not CC0 (avoid unless you're happy with their terms): Pixabay (its own
licence), Kevin MacLeod / incompetech (needs credit), YouTube Audio
Library.
