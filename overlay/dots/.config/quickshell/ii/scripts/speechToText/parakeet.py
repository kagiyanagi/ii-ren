"""Parakeet v3 on sherpa-onnx, run by session.py with the runtime's own Python.

Started with the recording, so the model is loaded by the time it ends. Reads pieces of
16 kHz mono s16 audio from stdin, each behind its length (4 bytes, little endian), and
answers each with one JSON line.
"""
import array
import json
import os
import sys

import sherpa_onnx


def main() -> None:
    folder, threads = sys.argv[1], int(sys.argv[2])
    recognizer = sherpa_onnx.OfflineRecognizer.from_transducer(
        encoder=os.path.join(folder, "encoder.int8.onnx"),
        decoder=os.path.join(folder, "decoder.int8.onnx"),
        joiner=os.path.join(folder, "joiner.int8.onnx"),
        tokens=os.path.join(folder, "tokens.txt"),
        num_threads=threads, model_type="nemo_transducer")
    pipe = sys.stdin.buffer
    while len(head := pipe.read(4)) == 4:
        samples = array.array("h", pipe.read(int.from_bytes(head, "little")))
        stream = recognizer.create_stream()
        stream.accept_waveform(16000, [sample / 32768 for sample in samples])
        recognizer.decode_stream(stream)
        print(json.dumps(stream.result.text), flush=True)


if __name__ == "__main__":
    main()
