#!/bin/bash
# ./make.sh song.mp3        everything
# ./make.sh song.mp3 fx     only the effects and the encode, on frames that are already there
# ./make.sh song.mp3 mix    only put the sound on
# needs node + playwright, ffmpeg, gcc, python3 + pillow, and the inter fonts. run ./song "down2 khel" once first for the cover
set -e;cd "$(dirname "$0")";mkdir -p build;song="$1"
[ "$2" = mix ]||{
[ "$2" = fx ]||{ rm -rf build/clip;node shots.js;}
python3 - <<'P'
from PIL import Image,ImageDraw,ImageFont,ImageFilter
F=ImageFont.truetype('/usr/share/fonts/opentype/inter/InterDisplay-SemiBold.otf',58);o=open('build/captions.raw','wb')
for s in ['press two keys. just type.','the notch knows the words','watch your downloads','raining outside? rains in here','it speaks plain english','a real terminal in there','all your ai chats, one place']:
    a=Image.new('L',(1080,1920));d=ImageDraw.Draw(a);d.text((540,1492),s,255,F,anchor='mm');sh=a.filter(ImageFilter.GaussianBlur(14)).point(lambda v:min(255,int(v*2.1)))
    m=Image.merge('LA',(a,Image.composite(a,sh,a)));o.write(m.tobytes())
P
gcc -O3 -march=native -ffast-math -fopenmp fx.c -o build/fx -lm
enc=(-c:v libx264 -preset medium -crf 17 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv)
ffmpeg -v error -framerate 60 -i build/clip/%04d.jpg -vf scale=out_range=pc,format=gray -f rawvideo - | build/fx build/captions.raw | ffmpeg -v error -y -f rawvideo -pix_fmt gray -s 1080x1920 -r 60 -i - -vf scale=in_range=pc:out_range=tv:out_color_matrix=bt709,format=yuv420p,lutyuv=u=128:v=128 "${enc[@]}" build/v.mp4
}
# 10.642s in is the "one, two, three" before the drop
ffmpeg -v error -y -i build/v.mp4 -ss 10.642 -i "$song" -map 0:v -map 1:a -c:v copy -af "afade=t=in:d=0.012,afade=t=out:st=25.7:d=0.95,loudnorm=I=-14:TP=-1.5:LRA=9" -ar 48000 -c:a aac -b:a 256k -t 26.667 -movflags +faststart potassium-jugg.mp4
ffmpeg -v error -y -i potassium-jugg.mp4 -map 0:v -c copy -movflags +faststart potassium-jugg-silent.mp4
