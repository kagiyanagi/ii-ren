#!/usr/bin/env python3
"""The shell's event sounds and its volume tick, on streams that stay linked and corked.

A MediaPlayer opens and links a new stream per sound, ~50 ms of WirePlumber's work before
a tick is heard. Here every sound is decoded once and a play is a write and an uncork. The
tick plays when the output reports a new level, and is never cut short: a change while one
plays sounds once more when it ends, at the level reached by then.

Usage: player.py <shell pid> <cache dir>, then one JSON array per line on stdin:
  ["want", path...] / ["tick", path or ""] / ["play", "blip"|"event", path] / ["volume", 0..1]
  ["drag", true|false]: a volume slider is held, so the ticks are spaced out (DRAG_SPACING)
"""
import array
import ctypes
import hashlib
import json
import os
import subprocess
import sys
import time

RATE, CHANNELS, FRAME = 48000, 2, 4
GENERAL_VOICES = 2


class Levels:
    """Which level reports from the sound server are a change someone made.

    Every output's last level is kept, so when the tick's stream moves to a new default it
    finds that output's own: switching is not a change, and the first press on it ticks.
    An output's first report, at startup or as it appears, only sets its level. A mute
    leaves the level where it was, so it does not tick.
    The default output counts as well: EasyEffects moves the tick's stream onto its own
    sink, whose level the volume keys never touch.
    """

    def __init__(self):
        self.levels = {}
        self.followed = None
        self.default = None  # the default output's name

    def follow(self, sink):
        self.followed = sink

    def report(self, sink, level, name=None):
        """Keep an output's level; True when it is the tick's or the default output and the level moved."""
        before = self.levels.get(sink)
        self.levels[sink] = level
        heard = sink == self.followed or (name is not None and name == self.default)
        return heard and before is not None and level != before

    def removed(self, sink):
        self.levels.pop(sink, None)


pa = ctypes.CDLL("libpulse.so.0")
P = ctypes.c_void_p
CONTEXT_CB = ctypes.CFUNCTYPE(None, P, P)
STREAM_CB = ctypes.CFUNCTYPE(None, P, P)
SUCCESS_CB = ctypes.CFUNCTYPE(None, P, ctypes.c_int, P)
EVENT_CB = ctypes.CFUNCTYPE(None, P, ctypes.c_int, ctypes.c_uint32, P)


class SampleSpec(ctypes.Structure):
    _fields_ = [("format", ctypes.c_int), ("rate", ctypes.c_uint32), ("channels", ctypes.c_uint8)]


class BufferAttr(ctypes.Structure):
    _fields_ = [(n, ctypes.c_uint32) for n in ("maxlength", "tlength", "prebuf", "minreq", "fragsize")]


class ChannelMap(ctypes.Structure):
    _fields_ = [("channels", ctypes.c_uint8), ("map", ctypes.c_int * 32)]


class CVolume(ctypes.Structure):
    _fields_ = [("channels", ctypes.c_uint8), ("values", ctypes.c_uint32 * 32)]


class SinkInfo(ctypes.Structure):
    """pa_sink_info as far as its level; libpulse only ever lends it by pointer."""
    _fields_ = [("name", ctypes.c_char_p), ("index", ctypes.c_uint32), ("description", ctypes.c_char_p),
                ("sample_spec", SampleSpec), ("channel_map", ChannelMap), ("owner_module", ctypes.c_uint32),
                ("volume", CVolume), ("mute", ctypes.c_int)]


class ServerInfo(ctypes.Structure):
    """pa_server_info as far as the default output's name."""
    _fields_ = [("user_name", ctypes.c_char_p), ("host_name", ctypes.c_char_p),
                ("server_version", ctypes.c_char_p), ("server_name", ctypes.c_char_p),
                ("sample_spec", SampleSpec), ("default_sink_name", ctypes.c_char_p)]


SINK_CB = ctypes.CFUNCTYPE(None, P, ctypes.POINTER(SinkInfo), ctypes.c_int, P)
SERVER_CB = ctypes.CFUNCTYPE(None, P, ctypes.POINTER(ServerInfo), P)


def fn(name, restype, *argtypes):
    f = getattr(pa, name)
    f.restype, f.argtypes = restype, argtypes
    return f


ml_new = fn("pa_threaded_mainloop_new", P)
ml_api = fn("pa_threaded_mainloop_get_api", P, P)
ml_start = fn("pa_threaded_mainloop_start", ctypes.c_int, P)
ml_lock = fn("pa_threaded_mainloop_lock", None, P)
ml_unlock = fn("pa_threaded_mainloop_unlock", None, P)
ml_wait = fn("pa_threaded_mainloop_wait", None, P)
ml_signal = fn("pa_threaded_mainloop_signal", None, P, ctypes.c_int)
ml_in_thread = fn("pa_threaded_mainloop_in_thread", ctypes.c_int, P)
props_new = fn("pa_proplist_new", P)
props_set = fn("pa_proplist_sets", ctypes.c_int, P, ctypes.c_char_p, ctypes.c_char_p)
ctx_new = fn("pa_context_new_with_proplist", P, P, ctypes.c_char_p, P)
ctx_on_state = fn("pa_context_set_state_callback", None, P, CONTEXT_CB, P)
ctx_on_event = fn("pa_context_set_subscribe_callback", None, P, EVENT_CB, P)
ctx_connect = fn("pa_context_connect", ctypes.c_int, P, ctypes.c_char_p, ctypes.c_int, P)
ctx_state = fn("pa_context_get_state", ctypes.c_int, P)
ctx_subscribe = fn("pa_context_subscribe", P, P, ctypes.c_uint32, SUCCESS_CB, P)
ctx_sink = fn("pa_context_get_sink_info_by_index", P, P, ctypes.c_uint32, SINK_CB, P)
ctx_sinks = fn("pa_context_get_sink_info_list", P, P, SINK_CB, P)
ctx_server = fn("pa_context_get_server_info", P, P, SERVER_CB, P)
st_new = fn("pa_stream_new_with_proplist", P, P, ctypes.c_char_p, ctypes.POINTER(SampleSpec), P, P)
st_on_state = fn("pa_stream_set_state_callback", None, P, STREAM_CB, P)
st_on_moved = fn("pa_stream_set_moved_callback", None, P, STREAM_CB, P)
st_connect = fn("pa_stream_connect_playback", ctypes.c_int, P, ctypes.c_char_p,
                ctypes.POINTER(BufferAttr), ctypes.c_int, P, P)
st_state = fn("pa_stream_get_state", ctypes.c_int, P)
st_sink = fn("pa_stream_get_device_index", ctypes.c_uint32, P)
st_unref = fn("pa_stream_unref", None, P)
st_write = fn("pa_stream_write", ctypes.c_int, P, ctypes.c_char_p, ctypes.c_size_t, P, ctypes.c_int64, ctypes.c_int)
st_flush = fn("pa_stream_flush", P, P, SUCCESS_CB, P)
st_cork = fn("pa_stream_cork", P, P, ctypes.c_int, SUCCESS_CB, P)
st_drain = fn("pa_stream_drain", P, P, SUCCESS_CB, P)
op_cancel = fn("pa_operation_cancel", None, P)
op_unref = fn("pa_operation_unref", None, P)

CONTEXT_READY, CONTEXT_FAILED, CONTEXT_TERMINATED = 4, 5, 6
STREAM_CREATING, STREAM_READY = 1, 2
S16LE, START_CORKED = 3, 0x0001
MASK_SINK, FACILITY, FACILITY_SINK, EVENT_KIND, EVENT_REMOVE = 0x0001, 0x000F, 0x0000, 0x0030, 0x0020
MASK_SERVER, FACILITY_SERVER = 0x0080, 0x0007
NO_CALLBACK = SUCCESS_CB()

mainloop = context = blip = None
general = []
levels = Levels()
tick = None  # the tick's samples, or None while the shell wants no tick; read on the mainloop thread
spaced = None  # the tick and DRAG_SPACING of its length in silence, played while dragging
dragging = False
# Back to back, a dragged slider's ticks were a stream of blips: one every ~90 ms. With this
# much silence after each, one every ~150 ms (measured on a null sink, 2026-12-20).
DRAG_SPACING = 0.75


def done(op):
    if op:
        op_unref(op)


def proplist(**values):
    p = props_new()
    for key, value in values.items():
        props_set(p, key.replace("_", ".").encode(), str(value).encode())
    return p


@CONTEXT_CB
def on_context_state(ctx, _userdata):
    if ctx_state(ctx) in (CONTEXT_FAILED, CONTEXT_TERMINATED):
        # No server, or it went away (a restart, an update), and with it the level reports
        # the tick waits on. The shell starts this again.
        os.write(2, b"player: no sound server\n")
        os._exit(1)
    ml_signal(mainloop, 0)


@STREAM_CB
def on_stream_state(_stream, _userdata):
    ml_signal(mainloop, 0)


@STREAM_CB
def on_tick_state(stream, _userdata):
    if st_state(stream) == STREAM_READY:
        levels.follow(st_sink(stream))
    ml_signal(mainloop, 0)


@STREAM_CB
def on_tick_moved(stream, _userdata):
    # A new default output: WirePlumber moved the stream, and the tick follows it.
    levels.follow(st_sink(stream))


@SINK_CB
def on_sink(_ctx, info, eol, _userdata):
    if eol or not info:
        return
    volume = info.contents.volume
    name = info.contents.name.decode() if info.contents.name else None
    if levels.report(info.contents.index, max(volume.values[:volume.channels], default=0), name) and tick:
        blip.request(spaced if dragging else tick)


@SERVER_CB
def on_server(_ctx, info, _userdata):
    if info and info.contents.default_sink_name:
        levels.default = info.contents.default_sink_name.decode()


@EVENT_CB
def on_event(ctx, kind, index, _userdata):
    # A state, port or latency change reports too; only a level that moved ticks.
    if kind & FACILITY == FACILITY_SERVER:  # the default output may have changed
        done(ctx_server(ctx, on_server, None))
        return
    if kind & FACILITY != FACILITY_SINK:
        return
    if kind & EVENT_KIND == EVENT_REMOVE:
        levels.removed(index)
    else:
        done(ctx_sink(ctx, index, on_sink, None))


class Voice:
    """One corked stream. Playing writes the samples, uncorks and drains; drained, it corks."""

    def __init__(self, name, follows=False):
        self.name = name
        self.follows = follows
        self.stream = None
        self.drain = None
        self.queued = None
        self.idle_since = 0.0
        self.on_drained = SUCCESS_CB(self._drained)  # held: libpulse keeps only the pointer

    def connect(self):
        # Called with the mainloop locked. The stream is ready a server round trip later.
        if self.stream:
            st_unref(self.stream)
        spec = SampleSpec(S16LE, RATE, CHANNELS)
        # No media.role: PipeWire files "event" under the Notification role, whose saved
        # mute in WirePlumber silenced every event stream of every app on this machine with
        # no error (Qt's SoundEffect included). The shell's Sounds page is the control.
        props = proplist(media_name=f"Shell sounds ({self.name})")
        self.stream = st_new(context, f"Shell sounds ({self.name})".encode(), ctypes.byref(spec), None, props)
        st_on_state(self.stream, on_tick_state if self.follows else on_stream_state, None)
        if self.follows:
            st_on_moved(self.stream, on_tick_moved, None)
        # prebuf 0: an uncork starts playback at once, however short the sound.
        # tlength: how far ahead the server buffers, which is what a sound waits behind.
        latency = RATE * FRAME * 20 // 1000
        attr = BufferAttr(0xFFFFFFFF, latency, 0, 0xFFFFFFFF, 0xFFFFFFFF)
        st_connect(self.stream, None, ctypes.byref(attr), START_CORKED, None, None)

    def ready(self):
        # Called with the mainloop locked. A lost stream connects again, and off the mainloop's
        # thread this waits for it. A tick is played on that thread, where a wait never ends:
        # the tick that finds its stream lost is skipped.
        if not self.stream or st_state(self.stream) not in (STREAM_CREATING, STREAM_READY):
            done(self.drain)  # a lost stream's drain never reports
            self.drain = None
            self.connect()
        if not ml_in_thread(mainloop):
            while st_state(self.stream) == STREAM_CREATING:
                ml_wait(mainloop)
        return st_state(self.stream) == STREAM_READY

    def play(self, pcm):
        # Called with the mainloop locked. Cuts short whatever this voice is playing.
        if not self.ready():
            return
        self.queued = None
        if self.drain:
            op_cancel(self.drain)
            done(self.drain)
            self.drain = None
            done(st_flush(self.stream, NO_CALLBACK, None))
        st_write(self.stream, pcm, len(pcm), None, 0, 0)
        done(st_cork(self.stream, 0, NO_CALLBACK, None))
        self.drain = st_drain(self.stream, self.on_drained, None)
        self.idle_since = float("inf")

    def request(self, pcm):
        # Called with the mainloop locked. Plays now, or once what is playing has ended; of
        # several asked for meanwhile, only the last.
        if self.drain and st_state(self.stream) == STREAM_READY:
            self.queued = pcm
        else:
            self.play(pcm)

    def _drained(self, stream, _success, _userdata):
        # On the mainloop thread, locked. A cancelled drain never gets here.
        done(self.drain)
        self.drain = None
        if self.queued is not None:
            self.play(self.queued)
            return
        done(st_cork(stream, 1, NO_CALLBACK, None))
        self.idle_since = time.monotonic()


def decode(path, cache_dir):
    stat = os.stat(path)
    key = hashlib.md5(path.encode()).hexdigest()[:16]
    cached = os.path.join(cache_dir, f"{key}-{int(stat.st_mtime)}.s16")
    try:
        with open(cached, "rb") as f:
            return f.read()
    except FileNotFoundError:
        pass
    pcm = subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-i", path,
                          "-f", "s16le", "-ac", str(CHANNELS), "-ar", str(RATE), "-"],
                         capture_output=True, check=True, timeout=20).stdout
    os.makedirs(cache_dir, exist_ok=True)
    with open(cached + ".part", "wb") as f:
        f.write(pcm)
    os.replace(cached + ".part", cached)
    return pcm


def main():
    global mainloop, context, blip, general, dragging
    shell_pid, cache_dir = sys.argv[1], sys.argv[2]
    decoded = {}  # path -> raw samples at full level
    scaled = {}   # path -> (volume, samples at that volume)
    volume = 1.0
    tick_path = ""

    def samples(path):
        if path not in decoded:
            decoded[path] = decode(path, cache_dir)
        raw = decoded[path]
        if volume >= 1.0:
            return raw
        level, pcm = scaled.get(path, (None, None))
        if level != volume:
            values = array.array("h", raw)
            pcm = array.array("h", [int(v * volume) for v in values]).tobytes()
            scaled[path] = (volume, pcm)
        return pcm

    def set_tick():
        global tick, spaced
        pcm = samples(tick_path) if tick_path else None  # decoded here, not on the mainloop thread
        gap = bytes(int(len(pcm) * DRAG_SPACING) // FRAME * FRAME) if pcm else b""
        ml_lock(mainloop)
        tick = pcm
        spaced = pcm + gap if pcm else None
        ml_unlock(mainloop)

    mainloop = ml_new()
    props = proplist(application_name="quickshell", application_process_id=shell_pid,
                     application_icon_name="audio-volume-high")
    context = ctx_new(ml_api(mainloop), b"quickshell", props)
    ctx_on_state(context, on_context_state, None)
    ml_lock(mainloop)
    ctx_connect(context, None, 0, None)
    ml_start(mainloop)
    while ctx_state(context) != CONTEXT_READY:  # a failure ends the process (on_context_state)
        ml_wait(mainloop)
    ctx_on_event(context, on_event, None)
    done(ctx_subscribe(context, MASK_SINK | MASK_SERVER, NO_CALLBACK, None))
    done(ctx_server(context, on_server, None))
    done(ctx_sinks(context, on_sink, None))  # every output's level, before any change counts
    blip = Voice("tick", follows=True)
    general = [Voice(f"event {i + 1}") for i in range(GENERAL_VOICES)]
    for voice in (blip, *general):
        voice.connect()  # all at once; a sound asked for sooner waits for its own
    ml_unlock(mainloop)

    for line in sys.stdin:
        try:
            command, *args = json.loads(line)
            if command == "want":
                wanted = set(args)
                for path in list(decoded):
                    if path not in wanted:
                        decoded.pop(path, None)
                        scaled.pop(path, None)
                for path in wanted:
                    samples(path)
            elif command == "volume":
                volume = max(0.0, min(1.0, float(args[0])))
                set_tick()
            elif command == "tick":
                tick_path = args[0] if args else ""
                set_tick()
            elif command == "drag":
                ml_lock(mainloop)
                dragging = bool(args[0])
                ml_unlock(mainloop)
            elif command == "play":
                name, path = args
                pcm = samples(path)
                ml_lock(mainloop)
                try:
                    if name == "blip":
                        blip.request(pcm)
                    else:
                        min(general, key=lambda v: v.idle_since).play(pcm)
                finally:
                    ml_unlock(mainloop)
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            print(f"player: {line.strip()}: {error}", file=sys.stderr, flush=True)


if __name__ == "__main__":
    main()
