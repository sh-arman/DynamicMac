#!/bin/sh
# See README.md in this folder. WORK is an empty folder outside the repository.
S=${WORK:?Set WORK to a folder}; V=$(cd "$(dirname "$0")/../public/assets/videos" && pwd)
cd $S
two() { ffmpeg -v error -y -i $1 $2 -an -c:v libx264 -preset slow -crf $4 -pix_fmt yuv420p -profile:v high -movflags +faststart $V/$3.mp4; ffmpeg -v error -y -i $1 $2 -an -c:v libvpx-vp9 -crf $5 -b:v 0 -row-mt 1 -threads 4 -cpu-used 3 -pix_fmt yuv420p $V/$3.webm; }
case $1 in
 hero|battery) at=5.4; [ $1 = battery ] && at=6.2
  ffmpeg -v error -y -i enc/$1.mkv -filter_complex "[0]split[a][b];[a]trim=start=$at,setpts=PTS-STARTPTS[x];[b]trim=end=$at,setpts=PTS-STARTPTS[y];[x][y]concat" -c:v libx264 -crf 8 -preset veryfast enc/$1-r.mkv
  two enc/$1-r.mkv "" $1 24 36;;
 search) ffmpeg -v error -y -i raw/search.mov -filter_complex "fps=30,crop=1400:875:500:130,scale=1200:750:flags=lanczos,tpad=stop_mode=clone:stop_duration=1.5,format=yuv420p" -c:v libx264 -crf 8 enc/search-c.mkv; two enc/search-c.mkv "" search 22 33;;
 scrub) ffmpeg -v error -y -i enc/hero.mkv -filter_complex "[0]split[a][b];[a]trim=0.8:2.0,setpts=PTS-STARTPTS[x];[b]trim=3.75:5.2,setpts=PTS-STARTPTS[y];[x][y]concat,fps=30,scale=1600:1000" -an -c:v libx264 -preset slow -crf 27 -g 1 -pix_fmt yuv420p -movflags +faststart $V/island-open.mp4;;
esac
