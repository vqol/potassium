#!/bin/sh
# joins build/seg/*.mkv with each sound. sh cut.sh <folder>   writes notch.mp4 (if there's a song) and notch-no-song.mp4
set -e; cd "$(dirname "$0")"; for s in build/seg/*.mkv; do echo "file '${s#build/}'"; done > build/list
ffmpeg -v error -y -f concat -safe 0 -i build/list -vf "scale=1080:1920:in_color_matrix=bt709:out_color_matrix=bt709,format=yuv420p" -r 60 -c:v libx264 -preset slow -crf 14 -maxrate 30M -bufsize 60M -profile:v high -level 4.2 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv build/picture.mp4
one() { # sound, loudness, out
  L=$(ffmpeg -hide_banner -i "$1" -af loudnorm=print_format=json -f null - 2>&1 | grep '"input_i"' | tr -dc '0-9.-'); G=$(python3 -c "print($2 - ($L))")
  ffmpeg -v error -y -i build/picture.mp4 -i "$1" -map 0:v -map 1:a -c:v copy -af "volume=${G}dB,aresample=192000,alimiter=limit=0.82:level=0:attack=2:release=60,aresample=48000" -c:a aac -b:a 256k -movflags +faststart "$3"; }
[ -f build/song.wav ] && one build/song.wav -16 "$1/notch.mp4"
one build/no-song.wav -26 "$1/notch-no-song.mp4"
