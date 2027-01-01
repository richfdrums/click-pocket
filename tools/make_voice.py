#!/usr/bin/env python3
"""Cuts a recording of someone counting "one, two, three ... eight" into the eight word files of a
count voice (ClickPocket/Sounds/Voices/count-<id>-1.caf ... count-<id>-8.caf).

The app does the rest when it loads them (CountWords.swift: trims the silence, finds where each word is
heard to start, and levels the eight to one loudness), so this only cuts: each word from a little
before its start to a little after its end, with a short fade at both ends, mono, 48 kHz Apple
Lossless, all eight scaled by one gain so the loudest peaks at -1 dBFS (their levels stay in step).

TyLean's recording is the default source. The words' start and end in seconds are below, read off the
file; to use another recording (the WAV from Freesound, which needs a login, or someone else's), pass
its own with --cuts: eight "start-end" pairs in seconds, comma-separated, for one to eight.

Needs ffmpeg and macOS's afconvert. Run from the repo root:

    python3 -I tools/make_voice.py ~/Downloads/Counting_1_to_10.wav
    python3 -I tools/make_voice.py other.wav --id ada --cuts "0.2-0.6,1.1-1.5,2-2.4,2.9-3.3,3.8-4.2,4.7-5.2,5.6-6.1,6.5-6.9"

To add a voice to the app: run this with a new --id, then add one entry to CountVoice.all
(ClickPocket/Sounds/CountVoice.swift): its id, a name, and where its credit goes.
"""

import argparse
import array
import math
import os
import shutil
import subprocess
import sys
import tempfile
import wave

RATE = 48_000
WORDS = ["one", "two", "three", "four", "five", "six", "seven", "eight"]

# TyLean Tuijl, "Counting_1_to_10", https://freesound.org/people/TyLean/sounds/390514/ (CC BY 3.0):
# where each word starts and ends, in seconds. "six" has a short gap inside it, so it is cut as a whole.
TYLEAN = [(0.125, 0.555), (1.385, 1.827), (2.515, 2.963), (3.643, 4.035),
          (4.677, 5.100), (5.586, 6.237), (6.644, 7.173), (7.775, 8.218)]

LEAD = 0.010   # kept before a word's start, so a soft beginning (the "th" of three) isn't cut
TAIL = 0.030   # and after its end, for the last of its sound
FADE_IN = 0.004
FADE_OUT = 0.020


def decode(path):
    """Mono float samples at RATE (a stereo file's channels averaged)."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         check=True, capture_output=True).stdout
    return array.array("f", raw)


def cut(samples, start, end):
    a = max(0, round((start - LEAD) * RATE))
    b = min(len(samples), round((end + TAIL) * RATE))
    word = list(samples[a:b])
    fade_in, fade_out = round(FADE_IN * RATE), round(FADE_OUT * RATE)
    for i in range(min(fade_in, len(word))):
        word[i] *= i / fade_in
    for i in range(min(fade_out, len(word))):
        word[len(word) - 1 - i] *= 0.5 * (1 - math.cos(math.pi * i / fade_out))
    return word


def write_caf(samples, path, scratch):
    pcm = array.array("h", (max(-32767, min(32767, round(x * 32767))) for x in samples))
    tmp = os.path.join(scratch, "tmp.wav")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())
    subprocess.run(["afconvert", "-f", "caff", "-d", "alac", tmp, path], check=True)


def parse_cuts(text):
    cuts = [tuple(float(x) for x in pair.split("-")) for pair in text.split(",")]
    if len(cuts) != len(WORDS) or any(len(c) != 2 or c[1] <= c[0] for c in cuts):
        sys.exit("--cuts needs eight start-end pairs, each end after its start")
    return cuts


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("source", help="the recording (WAV, MP3, anything ffmpeg reads)")
    parser.add_argument("--id", default="tylean", help="the voice's id: files are count-<id>-<n>.caf (default tylean)")
    parser.add_argument("--cuts", help="eight start-end pairs in seconds (default: TyLean's recording)")
    parser.add_argument("--out", default=os.path.join(here, "..", "ClickPocket", "Sounds", "Voices"))
    args = parser.parse_args()
    cuts = parse_cuts(args.cuts) if args.cuts else TYLEAN
    samples = decode(args.source)
    words = [cut(samples, s, e) for s, e in cuts]
    peak = max(abs(x) for w in words for x in w)
    if peak <= 0:
        sys.exit("the words are silent: check the source and the cuts")
    gain = 0.89 / peak  # -1 dBFS
    os.makedirs(args.out, exist_ok=True)
    scratch = tempfile.mkdtemp()
    try:
        for n, (name, word) in enumerate(zip(WORDS, words), start=1):
            path = os.path.join(args.out, f"count-{args.id}-{n}.caf")
            write_caf([x * gain for x in word], path, scratch)
            print(f"{name}: {len(word) / RATE:.3f} s -> {os.path.basename(path)}", file=sys.stderr)
    finally:
        shutil.rmtree(scratch)


if __name__ == "__main__":
    main()
