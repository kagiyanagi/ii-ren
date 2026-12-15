#!/usr/bin/env bash
# Fallback for Super+Shift+A when the shell is not running. Mirrors
# ScreenshotAction.qml: try uguu.se, then freeimage.host (5-minute expiry),
# and say so when neither hands back a URL instead of opening an empty search.
region=$(slurp) || exit 0
image=$(mktemp --suffix=.png)
trap 'rm -f "$image"' EXIT
grim -g "$region" "$image" || exit 1
imageLink=$({ curl -sf -m 20 -F "files[]=@$image;type=image/png" 'https://uguu.se/upload' \
        | jq -r '.files[0].url // empty' | grep -m1 '^https\?://' \
    || curl -sf -m 20 -F "source=@$image;type=image/png" -F format=txt -F expiration=PT5M \
        'https://freeimage.host/api/1/upload?key=6d207e02198a847aa98d0a2a901485a5' | grep -m1 '^https\?://'; })
if [ -n "$imageLink" ]; then
    xdg-open "https://lens.google.com/uploadbyurl?url=${imageLink}"
else
    notify-send -a Shell 'Image search failed' "Couldn't upload the selection for Lens. Check your connection and try again"
fi
