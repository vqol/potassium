#!/bin/sh
# joins build/seg/*.mkv with each sound. sh cut.sh <folder to put them in>
set -e; O=$(realpath "$1"); cd "$(dirname "$0")"; for s in build/seg/*.mkv; do echo "file '$(basename "$s")'"; done > build/seg/list
V="-c:v libx264 -preset slow -crf 13 -aq-mode 3 -sc_threshold 0 -profile:v high -level 4.2 -g 360 -threads 3 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv"
# a trace of grain, so the dark doesn't band
ffmpeg -v error -y -f concat -safe 0 -i build/seg/list -vf "scale=1080:1920:flags=lanczos+accurate_rnd,format=yuv420p,noise=c0s=2:c0f=t+u" -r 60 $V build/picture.mp4
L=$(ffmpeg -hide_banner -i build/song.wav -af loudnorm=print_format=json -f null - 2>&1 | grep '"input_i"' | tr -dc '0-9.-')
join() { ffmpeg -v error -y -i build/picture.mp4 -i "$1" -map 0:v -map 1:a -c:v copy -af "volume=$2dB,alimiter=limit=0.8:level=0:attack=2:release=60,aresample=48000" -c:a aac -b:a 256k -movflags +faststart -t 24 "$O/$3"; }
join build/song.wav "$(python3 -c "print(-16 - ($L))")" lock-screen.mp4; join build/bare.wav 6 lock-screen-no-song.mp4
