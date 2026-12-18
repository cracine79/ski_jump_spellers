#!/bin/zsh
# Imports downloaded sounds into the app (a tool, NOT part of the app).
#
# 1. Put the downloaded files in assets/audio/incoming/, named for what
#    they are (any format ffmpeg reads: .wav, .mp3, .ogg, .flac, ...):
#      husky.*  penguin.*  moose.*  bear.*  yeti.*   the animals' calls
#      theme.*                                       the background music
# 2. Run from the project root:  zsh tool/import_sounds.sh
#
# Each one is converted to .m4a (plays on iPhone and Android) and made a
# similar loudness to the rest. Animal calls also lose any silence at the
# start (so they play straight away) and are cut to at most 3 seconds.
# Results go to assets/audio/animals/ and assets/audio/music/. The
# incoming/ folder isn't bundled with the app. Needs ffmpeg
# (brew install ffmpeg).
#
# Afterwards, note where each sound came from in docs/sounds.md.

set -e
cd "$(dirname "$0")/.."
IN=assets/audio/incoming
mkdir -p "$IN" assets/audio/animals assets/audio/music

found=0
for file in "$IN"/*(N); do
  name=${${file:t}:r}
  case $name in
    husky|penguin|moose|bear|yeti)
      out=assets/audio/animals/$name.m4a
      # Trim leading silence, keep 3 s at most, fade the last bit, even out
      # the loudness.
      filter="silenceremove=start_periods=1:start_threshold=-45dB,atrim=0:3,afade=t=out:st=2.7:d=0.3,loudnorm=I=-16:TP=-1.5"
      ;;
    theme)
      out=assets/audio/music/theme.m4a
      filter="loudnorm=I=-18:TP=-1.5"
      ;;
    *)
      echo "skipped ${file:t}: name it husky, penguin, moose, bear, yeti or theme"
      continue
      ;;
  esac
  ffmpeg -loglevel error -y -i "$file" -af "$filter" -ac 2 -ar 44100 \
    -c:a aac -b:a 128k "$out"
  echo "${file:t} -> $out ($(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out" | cut -c1-4) s)"
  found=1
done
[[ $found == 1 ]] || echo "Nothing to import: put files in $IN/ first."
