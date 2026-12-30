#!/bin/sh
region=$(/usr/bin/slurp) || exit
out="$HOME/pictures/screenshot-$(date +%Y%m%d-%H%M%S).png"
/usr/bin/grim -g "$region" "$out" || exit
/usr/bin/wl-copy --type image/png < "$out"
