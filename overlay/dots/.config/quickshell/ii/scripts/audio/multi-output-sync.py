#!/usr/bin/env python3
"""Lines up the devices of a multi-output group. The combined sink already holds each device
back by the latency the others report, but Bluetooth ones report a guess. This writes what is
missing into the device's own latency offset: WirePlumber keeps it, the sink follows it live.

  multi-output-sync.py waits NAME...       how long each is held back, in ms
  multi-output-sync.py set NAME=MS...      hold them back by hand (all members in one call)
  multi-output-sync.py measure NAME...     play a sweep on each, time it by microphone, set it

One JSON object on stdout: {"waits": {name: ms}} or {"error": code, "names": [...]}.
"""
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import wave

RATE = 48000
SWEEP, GAP, LEAD, ROUNDS = 0.25, 0.8, 1.2, 4
# Quiet first: headphones at full volume may still be in somebody's ears.
LEVELS = (0.04, 0.12, 0.25)
HEARD = 7  # peak over median; noise alone stays under 4.5
AGREE = 0.003
PLAYER, RECORDER = "output.ii_multi_output_sync", "ii_sync_microphone"


class Failure(Exception):
    def __init__(self, code, names=()):
        super().__init__(code)
        self.answer = {"error": code, "names": list(names)}


class Graph:
    def __init__(self):
        self.objects = {o["id"]: o for o in json.loads(
            subprocess.run(["pw-dump"], check=True, capture_output=True, timeout=5).stdout)}

    def of(self, kind):
        return [o for o in self.objects.values() if o["type"].endswith(":" + kind) and o.get("info")]

    def node(self, name):
        return next((n for n in self.of("Node") if props(n).get("node.name") == name), None)

    def ports(self, node, direction):
        found = [p for p in self.of("Port") if props(p).get("node.id") == node["id"]
                 and p["info"]["direction"] == direction]
        return [p["id"] for p in sorted(found, key=lambda p: props(p).get("port.id", 0))]

    def sinks(self, names):
        nodes = {name: self.node(name) for name in names}
        gone = [name for name, node in nodes.items() if not node]
        if gone:
            raise Failure("gone", gone)
        return nodes

    def route(self, node):
        """The card's route that plays on this sink: where a latency offset is kept."""
        card = self.objects.get(props(node).get("device.id"))
        return card, next((r for r in params(card, "Route") if r["direction"] == "Output"
                           and r["device"] == props(node).get("card.profile.device")), None)

    def offset(self, node):
        _, route = self.route(node)
        if route:
            return route.get("props", {}).get("latencyOffsetNsec", 0) / 1e6
        return next((p.get("ns", 0) for p in params(node, "ProcessLatency")), 0) / 1e6

    def set_offset(self, node, ms):
        card, route = self.route(node)
        ns = round(ms * 1e6)
        if route:
            command = [str(card["id"]), "Route", json.dumps({
                "index": route["index"], "device": route["device"],
                "props": {"latencyOffsetNsec": ns}, "save": True})]
        else:  # A network speaker has no card; its offset lasts as long as it does
            command = [str(node["id"]), "ProcessLatency", json.dumps({"ns": ns})]
        subprocess.run(["pw-cli", "s", *command], check=True, capture_output=True, timeout=5)

    def microphone(self):
        """Never a Bluetooth one: opening it drops its headset to call quality."""
        chosen = next((e["value"].get("name") for m in self.objects.values() for e in m.get("metadata", [])
                       if e["key"] == "default.audio.source" and isinstance(e["value"], dict)), None)
        mics = [n for n in self.of("Node") if props(n).get("media.class", "").startswith("Audio/Source")
                and not props(n).get("node.name", "").startswith(("bluez_", "ii_multi_input"))]
        mics.sort(key=lambda n: (props(n).get("node.name") != chosen, -int(props(n).get("priority.session", 0))))
        if not mics:
            raise Failure("no-microphone")
        if any(p.get("mute") for p in params(mics[0], "Props")):
            raise Failure("microphone-muted")
        return mics[0]


def props(obj):
    return (obj or {}).get("info", {}).get("props") or {}


def params(obj, name):
    return ((obj or {}).get("info", {}).get("params") or {}).get(name) or []


def quanta():
    """Samples per cycle each running node works in: a follower's is its driver's."""
    out = subprocess.run(["pw-top", "-b", "-n", "2"], capture_output=True, text=True, timeout=8).stdout
    found, driver = {}, 0
    for line in out.splitlines():
        cells = line.split()
        if len(cells) < 5 or not cells[1].isdigit():
            continue
        if not {"+", "="} & set(cells):
            driver = int(cells[2])
        found[cells[-1]] = driver
    return found


def reported(node, quantum):
    """What PipeWire believes the sink's latency is, in ms."""
    for p in params(node, "Latency"):
        if p["direction"] == "Input":
            return p["minNs"] / 1e6 + (p["minRate"] + p["minQuantum"] * quantum) * 1000 / RATE
    return 0


def volume(node):
    """The sink's own, which scales the sweep after it leaves."""
    return next((max(p["channelVolumes"]) for p in params(node, "Props") if p.get("channelVolumes")), 1)


def waits(graph, nodes):
    offsets = {name: graph.offset(node) for name, node in nodes.items()}
    slowest = max(offsets.values())
    return {name: round(slowest - offset, 1) for name, offset in offsets.items()}


def hold(graph, nodes, held):
    """The combined sink waits for the largest offset, so the longest wait is offset zero."""
    longest = max(held.values())
    for name, node in nodes.items():
        graph.set_offset(node, longest - held[name])


def link(source, target):
    subprocess.run(["pw-link", str(source), str(target)], check=True, capture_output=True, timeout=5)


def sweep(np):
    t = np.arange(int(SWEEP * RATE)) / RATE
    return np.sin(2 * np.pi * (700 * t + 6300 * t * t / (2 * SWEEP))) * np.sqrt(np.hanning(len(t)))


def play_and_record(np, graph, nodes, mic, level, folder):
    """Every device's sweeps in one stream, a channel each, so they share one clock. The
    recording's second channel is that stream itself: it says when each sweep left."""
    pulse = sweep(np)
    count = len(nodes)
    starts = [[LEAD + (r * count + k) * GAP for r in range(ROUNDS)] for k in range(count)]
    seconds = LEAD + count * ROUNDS * GAP + 0.5
    sound = np.zeros((int(seconds * RATE), count + 1))
    # As loud from each, whatever its volume is set to
    gains = [min(0.9, level / max(volume(node), 0.01)) for node in nodes.values()]
    for k, times in enumerate(starts):
        for at in times:
            i = int(at * RATE)
            sound[i:i + len(pulse), k] += pulse * gains[k]
            sound[i:i + len(pulse), count] += pulse * 0.5
    played, heard = os.path.join(folder, "played.wav"), os.path.join(folder, "heard.wav")
    with wave.open(played, "wb") as f:
        f.setparams((count + 1, 2, RATE, 0, "NONE", ""))
        f.writeframes((sound * 32767).astype("<i2").tobytes())

    def start(tool, name, channels, *rest):
        own = {"node.name": name, "node.autoconnect": False, "node.dont-move": True,
               "application.name": "Multi-output sync"}
        return subprocess.Popen([tool, "-P", json.dumps(own), "--channel-map",
                                 ",".join(f"AUX{i}" for i in range(channels)), *rest],
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    children = []
    try:
        children.append(start("pw-record", RECORDER, 2, "--channels", "2", "--rate", str(RATE), heard))
        children.append(start("pw-play", PLAYER, count + 1, played))
        deadline = time.monotonic() + 4
        while True:
            now = Graph()
            player, recorder = now.node(PLAYER), now.node(RECORDER)
            outs = now.ports(player, "output") if player else []
            ins = now.ports(recorder, "input") if recorder else []
            if len(outs) == count + 1 and len(ins) == 2:
                break
            if time.monotonic() > deadline:
                raise Failure("no-start")
            time.sleep(0.05)
        link(now.ports(mic, "output")[0], ins[0])
        link(outs[count], ins[1])
        for out, name in zip(outs, nodes):
            for port in now.ports(now.sinks([name])[name], "input"):
                link(out, port)
        end = time.monotonic() + seconds + 0.5
        time.sleep(LEAD)
        latencies, quantum = Graph().sinks(nodes), quanta()
        latencies = {name: reported(node, quantum.get(name, 0)) for name, node in latencies.items()}
        time.sleep(max(0, end - time.monotonic()))
    finally:
        for child in children:
            child.send_signal(signal.SIGINT)
        for child in children:
            try:
                child.wait(2)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait()
    with wave.open(heard) as f:
        recording = np.frombuffer(f.readframes(f.getnframes()), "<i2").reshape(-1, 2) / 32768
    return recording, starts, latencies


def arrivals(np, recording, starts):
    """Seconds from a sweep leaving to it being heard, per device; None if it was not."""
    pulse = sweep(np)
    size = 1 << int(np.ceil(np.log2(len(recording) + len(pulse))))
    match = np.conj(np.fft.rfft(pulse, size))

    def correlate(channel, even):
        spectrum = np.fft.rfft(channel - channel.mean(), size)
        if even:  # A hum or a tune is loud in a few places: count every frequency alike
            level = np.abs(spectrum)
            spectrum = spectrum / (np.convolve(level, np.ones(401) / 401, "same") + 1e-9)
        spectrum = np.concatenate([spectrum * match, np.zeros(size // 2 - 1)])
        return np.fft.ifft(spectrum)[:len(channel)]

    sent, heard = np.abs(correlate(recording[:, 1], False)), correlate(recording[:, 0], True)
    every = sorted(at for times in starts for at in times)
    slack = max(1, len(sent) - int(every[-1] * RATE))
    zero = int(np.sum([sent[int(at * RATE):int(at * RATE) + slack] for at in every], 0).argmax())
    if sent.max() < 1:
        return [None] * len(starts)  # The stream never ran
    window, found = int(GAP * RATE), []
    for times in starts:
        cuts = [heard[zero + int(at * RATE):zero + int(at * RATE) + window] for at in times]
        cuts = np.stack([c for c in cuts if len(c) == window] or [np.zeros(window)])
        stacked = np.abs(cuts.sum(0))
        peak = int(stacked.argmax())
        near = slice(max(0, peak - RATE // 50), peak + RATE // 50)
        each = np.array([np.abs(c[near]).argmax() + near.start for c in cuts])
        agree = np.abs(each - peak) <= AGREE * RATE
        clear = stacked[peak] >= HEARD * max(np.median(stacked), 1e-9)
        found.append(float(np.median(each[agree])) / RATE if clear and agree.sum() * 2 > len(cuts) else None)
    return found


def measure(names):
    os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
    import numpy as np
    graph = Graph()
    nodes, mic = graph.sinks(names), graph.microphone()
    folder = tempfile.mkdtemp(prefix="ii-sync-", dir=os.environ.get("XDG_RUNTIME_DIR"))
    try:
        for level in LEVELS:
            recording, starts, latencies = play_and_record(np, graph, nodes, mic, level, folder)
            found = arrivals(np, recording, starts)
            if None not in found:
                break
        else:
            raise Failure("not-heard", [n for n, at in zip(names, found) if at is None])
    finally:
        shutil.rmtree(folder, ignore_errors=True)
    # What the device adds to what PipeWire knows, without the offset it has now
    graph = Graph()
    nodes = graph.sinks(names)
    extra = {n: at * 1000 - (latencies[n] - graph.offset(nodes[n])) for n, at in zip(names, found)}
    slowest = max(extra.values())
    hold(graph, nodes, {n: slowest - e for n, e in extra.items()})


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    command, names = sys.argv[1], sys.argv[2:]
    try:
        if command == "measure":
            measure(names)
        elif command == "set":
            held = {name: max(0.0, float(ms)) for name, _, ms in (a.rpartition("=") for a in names)}
            names = list(held)
            graph = Graph()
            hold(graph, graph.sinks(names), held)
        if command != "waits":
            time.sleep(0.15)  # The card tells its new offset a moment later
        graph = Graph()
        answer = {"waits": waits(graph, graph.sinks(names))}
    except Failure as failure:
        answer = failure.answer
    except Exception as error:  # The dialog waits for an answer, whatever broke
        print(f"[multi-output-sync] {error!r}", file=sys.stderr)
        answer = {"error": "failed", "names": []}
    print(json.dumps(answer))


if __name__ == "__main__":
    main()
