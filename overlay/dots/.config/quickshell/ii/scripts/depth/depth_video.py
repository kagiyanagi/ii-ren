"""The subject of a video wallpaper, for depth.py: a small grey video beside the original.

The shell plays it in step with the wallpaper and clears the widgets where it is light, so
the picture itself shows through and no colour can differ. The model takes seconds a frame,
so it cuts a few a second at most, only where the picture changed, and optical flow carries
those masks over the frames between. Where the flow lands on what the model then says, the
next cut waits longer. Every mask is kept in <key>.work/, so a cut that is stopped (a reload,
another picture) goes on from where it was.
"""

import json
import os
import shutil
import subprocess
import time
from fractions import Fraction
from pathlib import Path

# Bump when a video's cutout would come out different.
VERSION = 1
SUFFIXES = {".mp4", ".webm", ".mkv", ".avi", ".mov", ".m4v", ".ogv"}
# The mask's longer side: an edge is soft anyway, and this decodes for next to nothing.
MASK_SIZE = 1280
MAX_FPS = 60
KEYS_PER_SECOND = 5
LONGEST_GAP = 1.0  # seconds
# Share of pixels a carried mask may have wrong: below the first the gap doubles, above the
# second it starts over.
AGREES, STRAYS = 0.002, 0.01
# Mean difference (0-255) of two small grey frames: what counts as moved, and as a cut.
MOVED = 0.5
SCENE_CUT = 20
PROXY = (256, 144)
WORK_DAYS = 7


class VideoError(Exception):
    pass


def is_video(path):
    return Path(path).suffix.lower() in SUFFIXES


def prune_work(cutouts):
    """Work left by a cut nobody came back to."""
    for work in cutouts.glob("*.work"):
        if time.time() - work.stat().st_mtime > WORK_DAYS * 86400:
            shutil.rmtree(work, ignore_errors=True)


def probe(path):
    try:
        found = json.loads(subprocess.run(
            ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_streams", "-show_format",
             "-of", "json", path], capture_output=True, check=True).stdout)
        stream = found["streams"][0]
        width, height = int(stream["width"]), int(stream["height"])
        rate = Fraction(stream.get("avg_frame_rate") or "0/1")
        seconds = float(stream.get("duration") or found["format"]["duration"])
    except (OSError, subprocess.CalledProcessError, KeyError, IndexError, ValueError, ZeroDivisionError):
        raise VideoError("This video could not be read") from None
    if width <= 0 or height <= 0 or seconds <= 0 or rate <= 0:
        raise VideoError("This video could not be read")
    turn = next((int(side["rotation"]) for side in stream.get("side_data_list", []) if "rotation" in side), 0)
    if turn % 180:
        width, height = height, width
    return width, height, min(rate, Fraction(MAX_FPS)), seconds


def cut(video, meta_path, find_subject, no_subject, report):
    """Writes <key>.mp4 and returns what the shell needs to know about it."""
    import cv2
    import numpy as np

    source_w, source_h, fps, seconds = probe(video)
    shrink = min(1, MASK_SIZE / max(source_w, source_h))
    width, height = (max(2, round(side * shrink / 2) * 2) for side in (source_w, source_h))
    total = max(1, round(seconds * fps))
    work = meta_path.with_suffix(".work")
    work.mkdir(parents=True, exist_ok=True)
    os.utime(work)
    part = work / "part.mp4"
    result = {"video": True, "sourceWidth": source_w, "sourceHeight": source_h,
              "x": 0, "y": 0, "width": source_w, "height": source_h}

    flow = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_FAST)
    small = (width // 2, height // 2)
    grid = np.dstack(np.meshgrid(np.arange(width, dtype=np.float32), np.arange(height, dtype=np.float32)))

    class Frame:
        def __init__(self, index, data):
            self.index = index
            self.rgb = np.frombuffer(data, np.uint8).reshape(height, width, 3)
            grey = cv2.cvtColor(self.rgb, cv2.COLOR_RGB2GRAY)
            self.grey = cv2.resize(grey, small, interpolation=cv2.INTER_AREA)
            self.proxy = cv2.resize(grey, PROXY, interpolation=cv2.INTER_AREA).astype(np.float32)
            self.mask = None

    def apart(a, b):
        return float(np.abs(a.proxy - b.proxy).mean())

    coverages = []
    model_runs = 0

    def key(frame):
        nonlocal model_runs
        saved = work / f"{frame.index}.png"
        mask = cv2.imread(str(saved), cv2.IMREAD_GRAYSCALE) if saved.exists() else None
        if mask is None or mask.shape != (height, width):
            alpha = find_subject(frame.rgb)
            # The whole frame is no subject: this one frame shows the widgets.
            mask = (alpha * 255 + 0.5).astype(np.uint8) if alpha.mean() <= 0.85 else np.zeros((height, width), np.uint8)
            cv2.imwrite(str(work / "part.png"), mask)
            os.replace(work / "part.png", saved)
            model_runs += 1
        frame.mask = mask
        coverages.append(float(mask.mean()) / 255)
        return frame

    def carried(frame, source):
        """`source`'s mask, moved to where things are in `frame`."""
        motion = cv2.resize(flow.calc(frame.grey, source.grey, None), (width, height)) * 2
        at = grid + motion
        return cv2.remap(source.mask, at[..., 0], at[..., 1], cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)

    decoder = subprocess.Popen(
        ["ffmpeg", "-v", "error", "-nostdin", "-threads", "2", "-i", video, "-map", "0:v:0",
         "-vf", f"fps={fps}:start_time=0,scale={width}:{height}:flags=area",
         "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)
    encoder = subprocess.Popen(
        ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "gray", "-s", f"{width}x{height}",
         "-r", str(fps), "-i", "-", "-an", "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-bf", "0",
         "-g", str(max(1, round(fps))), "-pix_fmt", "yuv420p", "-threads", "2", str(part)], stdin=subprocess.PIPE)

    written = 0
    started = reported = time.monotonic()
    fresh_from = None

    def write(mask):
        nonlocal written, reported, fresh_from
        try:
            encoder.stdin.write(mask.tobytes())
        except BrokenPipeError:
            raise VideoError("ffmpeg could not write the cutout") from None
        written += 1
        now = time.monotonic()
        # The masks of an earlier run go by in no time and say nothing about the rest.
        if fresh_from is None and model_runs:
            fresh_from = (written - 1, started if written < 2 else now)
        if now - reported >= 0.5:
            reported = now
            eta = None
            if fresh_from and now - fresh_from[1] > 5 and written > fresh_from[0]:
                eta = round((now - fresh_from[1]) / (written - fresh_from[0]) * max(0, total - written))
            report(done=min(written, total), total=total, eta=eta)

    def write_between(before, frames, after):
        for frame in frames:
            if apart(frame, before) <= MOVED / 2:
                write(before.mask)
                continue
            mask = carried(frame, before).astype(np.float32)
            if after is not None:
                share = (frame.index - before.index) / (after.index - before.index)
                mask = mask * (1 - share) + carried(frame, after) * share
            write((mask + 0.5).astype(np.uint8))

    shortest = max(1, round(fps / KEYS_PER_SECOND))
    longest = max(shortest, round(fps * LONGEST_GAP))
    gap = shortest

    def next_gap(before, after):
        off = float((cv2.absdiff(carried(after, before), after.mask) > 64).mean())
        return min(longest, gap * 2) if off < AGREES else shortest if off > STRAYS else gap

    try:
        report(done=0, total=total, eta=None)
        last, waiting, index = None, [], 0
        while True:
            data = decoder.stdout.read(width * height * 3)
            if len(data) < width * height * 3:
                break
            frame = Frame(index, data)
            index += 1
            if last is None:
                last = key(frame)
                write(last.mask)
                continue
            previous = waiting[-1] if waiting else last
            if apart(frame, previous) > SCENE_CUT:
                # Nothing carries over a cut: the frames before it follow their own mask.
                if waiting:
                    write_between(last, waiting[:-1], key(waiting[-1]))
                    write(waiting[-1].mask)
                last, waiting, gap = key(frame), [], shortest
                write(last.mask)
            elif apart(frame, last) <= MOVED and not waiting:
                write(last.mask)
            elif frame.index - last.index >= gap and apart(frame, last) > MOVED:
                write_between(last, waiting, key(frame))
                gap = next_gap(last, frame)
                last, waiting = frame, []
                write(last.mask)
            else:
                # Only the newest can still be cut: the others are kept for their motion.
                if waiting:
                    waiting[-1].rgb = None
                waiting.append(frame)
                # Moved and came back: nothing new to cut, and nothing to hold on to.
                if len(waiting) > 2 * gap:
                    write_between(last, waiting, None)
                    waiting = []
        if waiting:
            write_between(last, waiting[:-1], key(waiting[-1]))
            write(waiting[-1].mask)
        if last is None:
            raise VideoError("This video could not be read")
        encoder.stdin.close()
        if encoder.wait() != 0:
            raise VideoError("ffmpeg could not write the cutout")
    finally:
        for program in (decoder, encoder):
            if program.poll() is None:
                program.kill()
                program.wait()

    coverage = float(np.median(coverages))
    result.update(coverage=round(coverage, 4), empty=no_subject(coverage), matte="", frames=written, cuts=len(coverages))
    if not result["empty"]:
        target = meta_path.with_suffix(".mp4")
        os.replace(part, target)
        result["matte"] = str(target)
    shutil.rmtree(work, ignore_errors=True)
    return result
