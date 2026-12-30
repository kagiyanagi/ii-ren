#!/usr/bin/env bash
# insert.sh paste|paste-shift|type|copy [ms per key]: puts the text on stdin into the window that
# has the keyboard, for services/DictationService.qml. paste-shift is a terminal's Ctrl+Shift+V.
# Prints "in" once the keys are pressed. Exit 3: it could not be put in, and is on the clipboard instead.
text=$(cat)

copy() { printf %s "$text" | wl-copy --type text/plain "$@" >/dev/null 2>&1; }

case $1 in
copy)
    copy
    exit ;;
type)
    sleep 0.2 # the shortcut's own keys are still down
    printf %s "$text" | wtype -d "${2:-5}" - && exit
    copy
    exit 3 ;;
esac

# Marked sensitive, both the text and what goes back after it stay out of the clipboard's history.
held=""
had=$(wl-paste --list-types 2>/dev/null)
for type in text/uri-list image/png 'text/plain;charset=utf-8' text/plain UTF8_STRING; do
    grep -qxF "$type" <<<"$had" || continue
    held=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/dictation.XXXXXX") && wl-paste --no-newline --type "$type" >"$held"
    break
done
trap '[ -z "$held" ] || rm -f "$held"' EXIT

copy --sensitive
sleep 0.2
# Through the compositor: wtype brings a keymap whose "v" is Escape's key, and with Ctrl and
# Shift held Hyprland opened the task manager.
mods=CTRL
[ "$1" = paste-shift ] && mods="CTRL SHIFT"
[ "$(hyprctl dispatch "hl.dsp.send_shortcut({ mods = \"$mods\", key = \"V\" })")" = ok ] || { copy; exit 3; }
echo in
sleep 0.5 # the window reads it when it gets to it
[ -z "$held" ] || wl-copy --sensitive --type "$type" <"$held" >/dev/null 2>&1
