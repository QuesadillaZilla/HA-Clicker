#!/bin/zsh
# Regenerates the screenshots in docs/images, showing the remote's real glass over
# made-up wallpapers.
#
# Privacy: the app runs with made-up settings passed as launch arguments (the argument
# domain wins over saved preferences, which are not changed), so no image shows the
# user's own server, devices, entities or shortcuts. For each shot, tools/glass-backdrop
# puts a made-up wallpaper in a window right behind the remote, covering everything else
# (other apps, the Dock) but never the menu bar, and only that area is captured. The
# capture is then put back into the whole wallpaper, so the remote has even margins.
# Still look at every image before committing it: a notification or a menu that opens
# during a shot would be captured too.
#
# Needs a debug build and an unlocked screen (macOS refuses captures while it's locked).
# Usage: DEBUG=1 ./build.sh && tools/docs-shots.sh
set -eu
cd "$(dirname "$0")/.."
# Keep the display awake until this script ends: captures of a sleeping screen fail.
caffeinate -dimu -w $$ &
out=docs/images
work=$(mktemp -d)
swiftc -O tools/windows.swift -o "$work/windows"
swiftc -O tools/frame-shot.swift -o "$work/frame-shot"
swiftc -O tools/glass-backdrop.swift -o "$work/backdrop"

# Demo settings: two made-up devices, a placeholder server, and default shortcuts.
lr=$(uuidgen); br=$(uuidgen)
tvs=$(printf '[{"id":"%s","name":"Living Room TV","subtitle":"Google TV","remoteEntity":"remote.living_room_tv","playerEntity":"media_player.living_room_tv"},{"id":"%s","name":"Bedroom TV","remoteEntity":"remote.bedroom_tv","playerEntity":"media_player.bedroom_tv"}]' "$lr" "$br" | xxd -p | tr -d '\n')
demo=(-url http://homeassistant.local:8123 -tvs "<$tvs>" -selectedTV "$lr" -keys "<7b7d>" -openShortcut "<00>" -hotKey none)

# shot <name> <wallpaper: aurora|sunset|lagoon> [app arguments…]
# Opens the remote, puts a wallpaper behind its largest window with a margin around it,
# captures that area, and writes $work/<name>.png.
shot() {
    local name=$1 style=$2; shift 2
    build/HA-Clicker.app/Contents/MacOS/HAClicker --preview --open --activate "${demo[@]}" "$@" >/dev/null 2>&1 &
    local app=$!
    # Wait until the window stops changing size: --show opens the typing area, drawer
    # or Settings after the remote, and they animate open. The preview closes itself a
    # couple of seconds after losing focus, so don't wait longer than needed.
    # With --show, first wait for the window to grow past the bare remote.
    local grow=0 first="" w h x y last="" same=0
    [[ " $* " == *" --show "* ]] && grow=1
    for i in $(seq 1 80); do
        local line="$("$work/windows" $app | awk '$3>200{print $2*$3, $2, $3, $4, $5}' | sort -rn | head -1)"
        local area=${line%% *} now=${line#* }
        [ -n "$line" ] && [ -z "$first" ] && first=$area
        if [ $grow = 1 ] && [ -n "$first" ] && [ "$area" -gt "$first" ]; then grow=0; same=0; fi
        if [ -n "$line" ] && [ "$now" = "$last" ]; then same=$((same + 1)); else same=0; fi
        last=$now
        [ $grow = 0 ] && [ $i -gt 10 ] && [ $same -ge 5 ] && break
        sleep 0.05
    done
    read w h x y <<< "$last"
    # Settings opens beside the remote: frame all of the app's big windows together.
    read w h x y <<< "$("$work/windows" $app | awk '$3>200{r=$4+$2; b=$5+$3; if(n==0||$4<l)l=$4; if(n==0||$5<t)t=$5; if(r>R)R=r; if(b>B)B=b; n++} END{print R-l, B-t, l, t}')"
    local m=90
    local cx=$((x - m)) cy=$((y - m)) cw=$((w + 2 * m)) ch=$((h + 2 * m))
    "$work/backdrop" make $style $cw $ch "$work/$name-wall.png"
    "$work/backdrop" show "$work/$name-wall.png" $cx $cy $cw $ch > "$work/shown.txt" &
    local backdrop=$!
    for i in $(seq 1 40); do [ -s "$work/shown.txt" ] && break; sleep 0.02; done
    sleep 0.15
    local _s sx sy sw sh
    read _s sx sy sw sh < "$work/shown.txt"
    screencapture -x -R$sx,$sy,$sw,$sh "$work/$name-cap.png"
    kill $backdrop $app
    : > "$work/shown.txt"
    "$work/backdrop" paste "$work/$name-wall.png" "$work/$name-cap.png" $((sx - cx)) $((sy - cy)) "$work/$name.png"
}

panel=(-size medium -windowStyle floating -appearance dark)
shot remote aurora -glassLevel medium "${panel[@]}"
shot apps sunset -glassLevel medium "${panel[@]}" --show apps
shot typing lagoon -glassLevel high "${panel[@]}" --show typing
shot popover sunset -glassLevel medium -size medium -windowStyle popover -appearance dark
for level in off low medium high; do shot glass-$level aurora -glassLevel $level "${panel[@]}"; done
for size in small medium large; do shot size-$size lagoon -glassLevel medium -size $size -windowStyle floating -appearance dark; done
for section in remote devices apps shortcuts connection; do
    shot settings-$section aurora -glassLevel medium "${panel[@]}" --show settings --scroll $section
done

f="$work/frame-shot"
$f $out/hero.png dark "$work/remote.png" "$work/apps.png" "$work/typing.png"
$f $out/glass.png dark "$work/glass-off.png" "$work/glass-low.png" "$work/glass-medium.png" "$work/glass-high.png"
$f $out/popover.png dark "$work/popover.png"
$f $out/typing.png dark "$work/typing.png"
$f $out/apps.png dark "$work/apps.png"
$f $out/sizes.png dark "$work/size-small.png" "$work/size-medium.png" "$work/size-large.png"
for section in remote devices apps shortcuts connection; do $f $out/settings-$section.png dark "$work/settings-$section.png"; done
rm -rf "$work"
echo "Updated $out. Look at every image before committing it."
