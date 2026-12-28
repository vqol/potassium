#!/bin/sh
# joins build/seg/*.mkv with each sound. sh cut.sh <folder>
set -e; cd "$(dirname "$0")"; for s in build/seg/*.mkv; do echo "file '$(basename "$s")'"; done > build/seg/list
make() { # sound, loudness, file
  L=$(ffmpeg -hide_banner -i "$1" -af loudnorm=print_format=json -f null - 2>&1 | grep '"input_i"' | tr -dc '0-9.-')
  G=$(python3 -c "print($2 - ($L))")
  ffmpeg -v error -y -f concat -safe 0 -i build/seg/list -i "$1" -map 0:v -map 1:a -vf "scale=in_color_matrix=bt709:out_color_matrix=bt709:in_range=tv:out_range=tv,format=yuv420p" -r 60 \
    -c:v libx264 -preset slow -crf 14 -profile:v high -level 4.2 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
    -af "volume=${G}dB,aresample=192000,alimiter=limit=0.8:level=0:attack=2:release=60,aresample=48000" -c:a aac -b:a 256k -movflags +faststart -t 24 "$3"
}
[ -f build/song.wav ] && make build/song.wav "-16" "$1/launcher.mp4"
make build/keys.wav "-24" "$1/launcher-no-song.mp4"
