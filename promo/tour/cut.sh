#!/bin/sh
# joins build/seg/*.mkv and the two sounds. sh cut.sh <folder>    writes tour.mp4 and tour-no-song.mp4 there
set -e; cd "$(dirname "$0")"; for s in build/seg/*.mkv; do echo "file 'seg/$(basename "$s")'"; done > build/list
[ -f build/picture.mp4 ] && [ -z "$(find build/seg -newer build/picture.mp4 -name '*.mkv')" ] || ffmpeg -v error -y -f concat -safe 0 -i build/list -an -vf "scale=in_color_matrix=bt709:out_color_matrix=bt709:in_range=tv:out_range=tv,format=yuv420p" -r 60 -c:v libx264 -preset slow -crf 14 -profile:v high -level 4.2 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv build/picture.mp4
join() { # sound, loudness, out
  L=$(ffmpeg -hide_banner -i "$1" -af loudnorm=print_format=json -f null - 2>&1 | grep '"input_i"' | tr -dc '0-9.-'); G=$(python3 -c "print($2 - ($L))")
  ffmpeg -v error -y -i build/picture.mp4 -i "$1" -map 0:v -map 1:a -c:v copy -af "volume=${G}dB,alimiter=limit=0.8:level=0:attack=2:release=60,aresample=48000" -c:a aac -b:a 256k -movflags +faststart "$3"; }
join build/song.wav -16 "$1/tour.mp4"; join build/noises.wav -27 "$1/tour-no-song.mp4"
