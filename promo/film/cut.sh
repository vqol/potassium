#!/bin/sh
# joins build/seg/{a,b,c}.mkv and build/raw.wav into the film. sh cut.sh <out.mp4>
set -e; cd "$(dirname "$0")"; for s in a b c; do echo "file 'seg/$s.mkv'"; done > build/list
L=$(ffmpeg -hide_banner -i build/raw.wav -af loudnorm=print_format=json -f null - 2>&1 | grep '"input_i"' | tr -dc '0-9.-')
G=$(python3 -c "print(-16 - ($L))")
ffmpeg -v error -y -f concat -safe 0 -i build/list -i build/raw.wav -map 0:v -map 1:a -vf "scale=1080:1920:flags=lanczos+accurate_rnd,format=yuv420p" -r 60 \
  -c:v libx264 -preset slow -crf 14 -profile:v high -level 4.2 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
  -af "volume=${G}dB,alimiter=limit=0.8:level=0:attack=2:release=60,aresample=48000" -c:a aac -b:a 256k -movflags +faststart -t 50.4 "$1"
