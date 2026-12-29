#!/usr/bin/env bash
# Reverse image search: search-image.sh FILE [ENGINE_URL]
#
# Google Lens gets the picture from the browser itself: a page that posts it is opened, so no
# file host ever holds the screenshot. Any other engine takes only a link, which is put after
# ENGINE_URL; for those the picture goes to a public host for temporary files.

file=$1
engine=${2:-https://lens.google.com/uploadbyurl?url=}
dir="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/image-search"
# A dead first DNS server costs a second then, not the usual five.
export RES_OPTIONS="timeout:1 attempts:2"

fail() {
    notify-send -a Shell "Image search failed" "$1"
    exit 1
}

mkdir -p "$dir" && chmod 700 "$dir" || fail "Could not write to the cache folder"
picture=$(mktemp "$dir/XXXXXX.jpg") || fail "Could not write to the cache folder"
trap 'rm -f "$picture"' EXIT
magick "${file}[0]" -background white -flatten -resize '1600x1600>' -quality 90 "jpg:$picture" 2>/dev/null \
    || fail "The picture could not be read"

if [[ $engine == *"//lens.google.com/"* ]]; then
    page=$(mktemp "$dir/XXXXXX.html") || fail "Could not write to the cache folder"
    {
        cat <<'HTML'
<!doctype html><meta charset="utf-8"><meta name="color-scheme" content="light dark"><title>Google Lens</title>
<body style="font:16px sans-serif;margin:2em">Sending the picture to Google Lens…
<form id="form" method="post" enctype="multipart/form-data" hidden><input type="file" name="encoded_image" id="picture"></form>
<script>
HTML
        printf 'const data = "%s";\n' "$(base64 -w 0 "$picture")"
        cat <<'HTML'
const files = new DataTransfer();
files.items.add(new File([Uint8Array.from(atob(data), c => c.charCodeAt(0))], "image.jpg", { type: "image/jpeg" }));
document.getElementById("picture").files = files.files;
const form = document.getElementById("form");
form.action = "https://lens.google.com/v3/upload?ep=ccm&s=&st=" + Date.now();
form.submit();
</script>
HTML
    } > "$page"
    # By the browser's own name: what opens .html files may be an editor.
    # Not xdg-settings, which takes a second to say it.
    browser=$(gio mime x-scheme-handler/https 2>/dev/null | grep -om1 '[^ ]*\.desktop$')
    { [[ -n $browser ]] && gtk-launch "$browser" "file://$page"; } >/dev/null 2>&1 || xdg-open "$page" \
        || fail "No browser could be opened"
    # The page opens as a tab of a window that may be on another workspace: go there.
    window=$(hyprctl clients -j | jq -r --arg app "${browser%.desktop}" '($app | ascii_downcase) as $app
        | [.[] | select(.class | ascii_downcase | . == $app or startswith($app + "-"))]
        | min_by(.focusHistoryID).address // empty')
    [[ -n $window ]] && hyprctl eval "hl.dispatch(hl.dsp.focus({ window = \"address:$window\" }))" >/dev/null
    # The screenshot does not stay in the cache once the browser has read it.
    (sleep 60; rm -f "$page") >/dev/null 2>&1 &
    disown
    exit 0
fi

link=$(curl -sS -m 30 -F "file=@$picture;filename=image.jpg" https://tmpfile.link/api/upload \
    | jq -r '.downloadLink // empty')
[[ -n $link ]] || fail "The picture could not be uploaded"
xdg-open "$engine$(jq -rn --arg link "$link" '$link | @uri')"
