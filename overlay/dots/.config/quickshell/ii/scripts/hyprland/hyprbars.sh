#!/usr/bin/env bash
# Makes hyprbars (hyprwm/hyprland-plugins) loaded in the running Hyprland: floating mode's
# title bars are drawn inside the compositor, in the same frame as their window. Exit 0 means
# loaded; anything else and the shell draws its own bars (FloatingMode.qml).
# A plugin is built for one exact Hyprland, so the build is keyed on the running commit and
# the plugin commit hyprpm.toml pins for it, plus hyprbars.patch; a patch that no longer
# applies builds the plain plugin. A mismatched build is refused by the plugin's own check.
set -euo pipefail

loaded() { hyprctl plugin list 2>/dev/null | grep -q "Plugin hyprbars"; }

out="${XDG_DATA_HOME:-$HOME/.local/share}/ii-ren/hyprbars"
src="${XDG_CACHE_HOME:-$HOME/.cache}/ii-ren/hyprland-plugins"
patch="$(dirname "$(readlink -f "$0")")/hyprbars.patch"
mkdir -p "$out"

# One run at a time: two builds in one tree once tore the build and crashed the compositor.
exec 9> "$out/.lock"
flock -w 900 9

commit=$(hyprctl version -j | jq -r .commit)
key="$commit $(sha1sum < "$patch" | cut -c1-12)"
fresh=$([[ -f $out/hyprbars.so && $(cat "$out/built-for" 2>/dev/null) == "$key" ]] && echo 1 || true)

if [[ ! $fresh ]]; then
    if [[ -d $src/.git ]]; then
        git -C "$src" fetch -q origin
    else
        git clone -q https://github.com/hyprwm/hyprland-plugins "$src"
    fi
    pin=$(git -C "$src" show origin/HEAD:hyprpm.toml | grep -F "\"$commit\"" | sed -E 's/.*", "([0-9a-f]+)".*/\1/' || true)
    # Built from a clean export in a directory of its own; the clone is only ever fetched.
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    git -C "$src" archive "${pin:-origin/HEAD}" hyprbars | tar -x -C "$work"
    if patch --dry-run -s -p1 -d "$work" < "$patch" > /dev/null; then
        patch -s -p1 -d "$work" < "$patch"
    else
        echo "hyprbars.sh: $patch does not apply; building without it" >&2
    fi
    make -C "$work/hyprbars" all > /dev/null 2>&1
    # By rename, never over the file: the compositor has the old one mapped.
    cp "$work/hyprbars/hyprbars.so" "$out/hyprbars.so.new"
    mv -f "$out/hyprbars.so.new" "$out/hyprbars.so"
    echo "$key" > "$out/built-for"
fi

[[ ${HYPRBARS_BUILD_ONLY:-} ]] && exit 0

# A crash report newer than the build with it in the backtrace turns it off for good, so a bad
# build cannot crash every login. Remove DISABLED by hand once a build is checked nested.
for report in "${XDG_CACHE_HOME:-$HOME/.cache}"/hyprland/hyprlandCrashReport*.txt; do
    if [[ -e $report && $report -nt $out/hyprbars.so ]] && grep -q "ii-ren/hyprbars/hyprbars.so" "$report"; then
        touch "$out/DISABLED"
    fi
done
[[ -e $out/DISABLED ]] && exit 1

loaded && [[ $fresh ]] && exit 0

# An older build still loaded goes first. Unloading clears its buttons and rules' effect; the
# shell declares both again once the flags that say they are there are gone.
if loaded; then
    hyprctl plugin unload "$out/hyprbars.so" > /dev/null
    hyprctl eval "ii_fm_buttons, ii_fm_bars_untagged, ii_fm_bars_tiled = nil, nil, nil" > /dev/null
fi
hyprctl plugin load "$out/hyprbars.so" > /dev/null
loaded
