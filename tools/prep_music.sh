#!/usr/bin/env bash
# Prepares a music file for the game: trims silence from both ends, sets the
# loudness to a common level and writes an Ogg Vorbis file into music/<kind>/.
#
#   tools/prep_music.sh <input file> <kind> [name] [extra]
#
# <kind> is the folder under music/ (menu, shop, level, boss, jingle). [name]
# defaults to the input's file name. [extra] is a number of seconds to cut
# from the start on top of the silence, for a track with a very quiet intro.
# Afterwards run: godot --headless --path . --import
set -euo pipefail

if [ $# -lt 2 ]; then
	sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
	exit 1
fi

src=$1
kind=$2
name=${3:-$(basename "${src%.*}")}
extra=${4:-0}
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/music/$kind/$name.ogg"
target=-16   # integrated loudness in LUFS, the same for every track
quiet=-50dB  # anything below this at the start counts as silence
tail=-40dB   # a faded-out ending is cut sooner, so the loop has no quiet gap

# A stray sound followed by a long silence in the opening seconds is cut too:
# the track starts where the last such silence ends.
skip=$(ffmpeg -hide_banner -nostdin -i "$src" -t 60 -af "silencedetect=noise=$quiet:d=1.5" -f null - 2>&1 \
	| awk '/silence_start:/ {s=$NF} /silence_end:/ {for (i=1;i<=NF;i++) if ($i=="silence_end:") e=$(i+1); if (s < last + 3.0) last=e} END {printf "%.3f", last+0}')

trim="atrim=start=$skip,asetpts=PTS-STARTPTS,silenceremove=start_periods=1:start_threshold=$quiet,atrim=start=$extra,asetpts=PTS-STARTPTS,areverse,silenceremove=start_periods=1:start_threshold=$tail,areverse"

# The same at the other end: a fade-out followed by a stray sound in the last
# seconds is cut where that quiet stretch begins.
read -r dur cut < <(ffmpeg -hide_banner -nostdin -i "$src" -af "$trim,silencedetect=noise=$tail:d=0.7" -f null - 2>&1 \
	| awk '/silence_start:/ {s=$NF} /time=/ {n=split($0, a, "time="); split(a[n], b, " "); split(b[1], c, ":"); d=c[1]*3600+c[2]*60+c[3]} END {printf "%.3f %.3f\n", d, s+0}')
if awk -v d="$dur" -v c="$cut" 'BEGIN {exit !(c > 0 && d - c < 4.0)}'; then
	trim="$trim,atrim=end=$cut"
fi

# Measure the trimmed track, then apply one fixed gain so dynamics are kept.
loud=$(ffmpeg -hide_banner -nostdin -i "$src" -af "$trim,ebur128" -f null - 2>&1 \
	| awk '/Integrated loudness:/ {f=1} f && /I:/ {v=$2} END {print v}')
gain=$(awk -v t="$target" -v l="$loud" 'BEGIN {printf "%.2f", t - l}')

mkdir -p "$(dirname "$out")"
ffmpeg -hide_banner -loglevel error -nostdin -y -i "$src" \
	-af "$trim,volume=${gain}dB,alimiter=limit=0.89:level=false" \
	-ar 44100 -c:a libvorbis -q:a 6 "$out"

echo "$out  (cut ${skip}s + ${extra}s from the start, was $loud LUFS, gain ${gain} dB)"
