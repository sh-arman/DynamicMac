#!/bin/sh
# See README.md in this folder. WORK is an empty folder outside the repository.
S=${WORK:?Set WORK to a folder}; V=$(cd "$(dirname "$0")/../public/assets/videos" && pwd)
cd $S; mkdir -p enc
out() { # src name crfh crfv
 ffmpeg -v error -y -i enc/$1.mkv -an -c:v libx264 -preset slow -crf $2 -pix_fmt yuv420p -profile:v high -movflags +faststart $V/$1.mp4
 ffmpeg -v error -y -i enc/$1.mkv -an -c:v libvpx-vp9 -crf $3 -b:v 0 -row-mt 1 -threads 4 -cpu-used 3 -pix_fmt yuv420p $V/$1.webm
}
case $1 in
 hero|battery|clipboard)
  T=""; [ $1 = clipboard ] && T=",tpad=stop_mode=clone:stop_duration=3"
  ffmpeg -v error -y -loop 1 -framerate 60 -i wall.png -i raw/$1.mov -filter_complex "[1]fps=60$T,scale=1382:-2,format=yuva444p[i];[0][i]overlay=(W-w)/2:0:shortest=1,scale=1600:1000:flags=lanczos,format=yuv420p" -c:v libx264 -crf 8 -preset veryfast enc/$1.mkv; out $1 24 36;;
 *)
  ffmpeg -v error -y -i raw/$1.mov -loop 1 -i raw/clipboard.png -filter_complex "[0]fps=30,split[a][v];[a]drawbox=c=0x1c1b26@1:t=fill:replace=1,format=rgba[b];[b][v]overlay[w];[1]crop=152:60:0:0[t];[w][t]overlay=0:0:shortest=1,scale=1600:1000:flags=lanczos,format=yuv420p" -c:v libx264 -crf 8 -preset veryfast enc/$1.mkv; out $1 22 33;;
esac
echo $1 done
