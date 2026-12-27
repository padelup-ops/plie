#!/bin/bash
# The App Store preview of one screen: make.sh CONFIG.json OUT.mp4   (python with numpy, scipy and opencv as $PY)
# Picture by cut.py, sound by sound.py, then Apple's format: H.264 at 30 frames a second, stereo AAC 256 kbit/s 48 kHz.
set -e
HERE=$(cd "$(dirname "$0")" && pwd); PY=${PY:-python3}; TMP=$(mktemp -d)
$PY "$HERE/cut.py" "$1" "$TMP/picture.mp4"
$PY "$HERE/sound.py" "$TMP/sound.wav"
ffmpeg -hide_banner -v error -y -i "$TMP/picture.mp4" -i "$TMP/sound.wav" -map 0:v:0 -map 1:a:0 -c:v copy \
  -af "loudnorm=I=-16:TP=-1.5:LRA=11" -c:a aac -b:a 256k -ar 48000 -ac 2 -shortest -movflags +faststart "$2"
rm -rf "$TMP"
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,sample_rate,channels:format=duration,size -of default=nw=1 "$2" | tr '\n' ' '; echo
