# Film the app again

The clips and screenshots show the real interface of DynamicMac 1.2.0, or 1.1.2 where nothing changed since, with made-up mail, events, music, clips and battery states. The readings of the system monitor are real ones of the recording Mac, with the list of apps limited to those of Apple and DynamicMac.

`demo.patch` adds the sample data and a director that plays a list of steps and films the app's own windows. The app needs no permission for that, and uses a temporary data folder. Never release this build.

```sh
export WORK=/tmp/dynamicmac-film
mkdir -p $WORK/demo && git archive v1.2.0 | tar x -C $WORK/demo
(cd $WORK/demo && git init -q && git apply $OLDPWD/website/recording/demo.patch)
cd website/recording
python3 wall.py          # draws the wallpaper, move wall.png to $WORK
sh build.sh
sh play.sh s1.txt        # s1: hero, battery. s2a: dashboard. s2b: calendar, mail. s3: system, settings, search. s4: clipboard, cleaner. s5: music. s6: settings, accounts, looks
sh enc.sh hero           # then enc2.sh for hero, battery, search, and enc2.sh scrub for island-open
```

You need Xcode, ffmpeg and macOS 15 or later. `enc.sh` for window clips also needs `raw/clipboard.png` from `s4.txt`. Posters are single frames, `npm run images` turns PNG files into AVIF and WebP.

These scripts were put together after filming, from the commands that made the current clips. They have not been run again in this form.
