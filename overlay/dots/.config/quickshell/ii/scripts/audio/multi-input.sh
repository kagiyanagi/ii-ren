#!/usr/bin/env bash
# Mixes several microphones into one source: multi-output.sh's twin, same commands.
# Not combine-stream: in source mode it can start with its queues full and stay
# silent (1 start in 7). A loopback per microphone feeds one virtual source instead.
# Passive: the microphones are open only while something records. Internal: the
# privacy indicator names that program. dont-fallback: an unplugged microphone waits
# for its return instead of recording the default source, which is this mix.
#
#   multi-input.sh status            prints the mixed source names, one per line
#   multi-input.sh set NAME [NAME…]  2+ names: (re)create the mix and make it
#                                    default; 1 name: tear down and make that
#                                    source default; 0 names: tear down

set -u
MIX=ii_multi_input
STATE="${XDG_RUNTIME_DIR:-/tmp}/ii-multi-input"
CONF="$STATE/mix.conf"
PIDFILE="$STATE/pid"
SOURCES="$STATE/sources"

running() {
    [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null
}

status() {
    running && [ -f "$SOURCES" ] && cat "$SOURCES"
}

teardown() {
    if running; then
        kill "$(cat "$PIDFILE")"
        for _ in $(seq 30); do
            pactl list short sources | cut -f2 | grep -qx "$MIX" || break
            sleep 0.1
        done
    fi
    rm -f "$PIDFILE" "$SOURCES"
}

write_conf() {
    local name member='node.dont-move = true node.dont-fallback = true node.linger = true node.passive = true'
    cat <<EOF
context.properties = { log.level = 1 }
context.spa-libs = {
    audio.convert.* = audioconvert/libspa-audioconvert
    support.*       = support/libspa-support
}
context.modules = [
    { name = libpipewire-module-rt flags = [ ifexists nofail ] }
    { name = libpipewire-module-protocol-native }
    { name = libpipewire-module-client-node }
    { name = libpipewire-module-adapter }
    { name = libpipewire-module-loopback
        args = {
            node.description = "Multi-input"
            audio.position = [ FL FR ]
            capture.props = { node.name = "${MIX}_mix" media.class = "Audio/Sink/Internal" }
            playback.props = { node.name = "$MIX" media.class = "Audio/Source" }
        }
    }
EOF
    for name in "$@"; do
        cat <<EOF
    { name = libpipewire-module-loopback
        args = {
            node.description = "Multi-input"
            audio.position = [ FL FR ]
            capture.props = { node.name = "input.${MIX}_$name" media.class = "Stream/Input/Audio/Internal" target.object = "$name" $member }
            playback.props = { node.name = "output.${MIX}_$name" media.class = "Stream/Output/Audio/Internal" target.object = "${MIX}_mix" $member }
        }
    }
EOF
    done
    echo "]"
}

case "${1:-status}" in
    status)
        status
        ;;
    set)
        shift
        mkdir -p "$STATE"
        teardown
        if [ "$#" -ge 2 ]; then
            write_conf "$@" > "$CONF"
            setsid pipewire -c "$CONF" >/dev/null 2>&1 < /dev/null &
            echo $! > "$PIDFILE"
            printf '%s\n' "$@" > "$SOURCES"
            # The source shows up a moment after the process starts, and
            # set-default-source on a missing one is silently ignored.
            for _ in $(seq 50); do
                pactl set-default-source "$MIX" 2>/dev/null
                [ "$(pactl get-default-source)" = "$MIX" ] && break
                sleep 0.1
            done
        elif [ "$#" -eq 1 ]; then
            pactl set-default-source "$1"
        fi
        status
        ;;
esac
