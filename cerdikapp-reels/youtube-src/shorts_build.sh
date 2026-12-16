#!/bin/bash
# usage: shorts_build.sh n
cd "$(dirname "$0")"; n=$1; d=shorts/s$n
N=$(python3 -c "import json,math;print(math.ceil(json.load(open('$d/timeline.json'))['dur']*30))")
PORTRAIT=1 TL=$PWD/$d/timeline.json node cap.js range 0 $N $d/video.mp4 > $d/render.log 2>&1
python3 mix.py $d/timeline.json $d/mix.wav $((n*20)) > /dev/null
ffmpeg -v error -y -i $d/video.mp4 -i $d/mix.wav -map 0:v -map 1:a -c:v copy -af "loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000" -c:a aac -b:a 160k -ac 2 -movflags +faststart -shortest $d/short.mp4
echo "done $n $(ffprobe -v error -show_entries format=duration -of csv=p=0 $d/short.mp4)"
