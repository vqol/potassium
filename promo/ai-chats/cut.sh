#!/bin/sh
# joins build/seg/*.mkv with both sounds. sh cut.sh <folder>
set -e; cd "$(dirname "$0")"; for s in a b c; do echo "file 'seg/$s.mkv'"; done > build/list
loud() { ffmpeg -hide_banner -i "$1" -af "$2" -f null - 2>&1 | grep '"input_i"' | tr -dc '0-9.-'; }
ffmpeg -v error -y -f concat -safe 0 -i build/list -vf "scale=1080:1920:flags=lanczos+accurate_rnd,format=yuv420p" -r 60 -c:v libx264 -preset slow -crf 13 -profile:v high -level 4.2 \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv build/picture.mp4
for n in song:-16:ai-chats plain:-26:ai-chats-no-song; do
  f=build/${n%%:*}.wav; r=${n#*:}; to=${r%%:*}; out=$1/${r#*:}.mp4
  g=$(python3 -c "print($to - ($(loud $f loudnorm=print_format=json)))"); l="volume=${g}dB,alimiter=limit=0.8:level=0:attack=2:release=60"
  g2=$(python3 -c "print($g + $to - ($(loud $f "$l,loudnorm=print_format=json")))")      # again, for what the limiter took
  ffmpeg -v error -y -i build/picture.mp4 -i $f -map 0:v -map 1:a -c:v copy -af "volume=${g2}dB,alimiter=limit=0.8:level=0:attack=2:release=60,aresample=48000" -c:a aac -b:a 256k -movflags +faststart -t 27.4334 "$out"
done
