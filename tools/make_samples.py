#!/usr/bin/env python3
"""Builds the app's sampled sounds (ClickPocket/Sounds/Samples) from two CC0 libraries:

- Big Rusty Drums by Karoryfer (the kit): https://github.com/sfzinstruments/karoryfer.big-rusty-drums
- VCSL, the Versilian Community Sample Library (percussion): https://github.com/sgossner/VCSL

Both are pinned to a commit below. For each sound it downloads the chosen files, sums the
mics to mono, trims the silence before the hit and the tail after it dies away, levels the
sound so its hardest hit peaks just under full scale (the softer layers keep their natural
level under it), and writes 48 kHz Apple Lossless CAF files plus samples.json, which the app
reads. Each sound has 1 to 3 velocity layers (soft to hard), each with 1 to 4 takes that the
app plays in turn.

Needs ffmpeg and macOS's afconvert. Run from the repo root:  python3 -I tools/make_samples.py
Downloads are cached in a folder outside the repo (--cache, default ~/Library/Caches).
"""

import argparse
import array
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
import wave

RATE = 48_000
BRD = ("sfzinstruments/karoryfer.big-rusty-drums", "f07ce00df34a46b6b08375be56fe116cf15782bc", "Samples/")
VCSL = ("sgossner/VCSL", "c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e", "")
STRUCK = "Idiophones/Struck Idiophones/"
DRUMS = "Membranophones/Struck Membranophones/"


def brd(folder, stem, layers, mics, takes=(1, 2, 3, 4)):
    """A Big Rusty Drums articulation: `folder` like 'snare_14/center', file stem like
    'sn_center', `layers` the vl numbers soft to hard, `mics` {mic folder: gain}."""
    return [[[(BRD, f"{folder}/{mic}/{stem}_vl{v}_rr{rr}.flac", gain) for mic, gain in mics.items()]
             for rr in takes] for v in layers]


def vcsl(folder, layers):
    """VCSL files: `layers` soft to hard, each a list of takes (file names in `folder`)."""
    return [[[(VCSL, folder + name, 1.0)] for name in takes] for takes in layers]


CLOSE_OH = {"cl": 1.0, "oh": 0.8}
# id, name, short name, section, longest it may ring (s), layers
SOUNDS = [
    ("kit.kick", "Kick", "Kick", "kit", 1.2, brd("kick_24/kick", "k", [3, 7, 10], {"kick": 1.0, "oh": 0.7})),
    ("kit.snare", "Snare", "Snare", "kit", 1.2,
     brd("snare_14/center", "sn_center", [3, 7, 10], {"top": 1.0, "btm": 0.5, "oh": 0.8})),
    ("kit.rimshot", "Rimshot", "Rim", "kit", 1.2,
     brd("snare_14/rimshot", "sn_rims", [2, 4, 6], {"top": 1.0, "btm": 0.5, "oh": 0.8})),
    ("kit.crossStick", "Cross-stick", "X-stick", "kit", 0.6,
     brd("snare_14/sidestick", "sn_ss", [1, 3, 4], {"top": 1.0, "oh": 0.8})),
    ("kit.hatClosed", "Closed hi-hat", "HH", "kit", 0.6, brd("hihat_14/cl", "ht_cl", [2, 4, 6], CLOSE_OH)),
    ("kit.hatTight", "Tight hi-hat", "HH tight", "kit", 0.4, brd("hihat_14/tc", "ht_tc", [3, 6, 8], CLOSE_OH)),
    ("kit.hatHalf", "Half-open hi-hat", "HH half", "kit", 1.2, brd("hihat_14/ho", "ht_ho", [1, 3, 4], CLOSE_OH)),
    ("kit.hatOpen", "Open hi-hat", "OH", "kit", 2.0, brd("hihat_14/open", "ht_open", [2, 4, 6], CLOSE_OH)),
    ("kit.hatPedal", "Pedal hi-hat", "HH foot", "kit", 0.5, brd("hihat_14/chik", "ht_chik", [2, 4, 5], CLOSE_OH)),
    ("kit.tomHigh", "High tom", "Tom 1", "kit", 1.8,
     brd("tom_14/center", "t14", [2, 4, 6], {"cl": 1.0, "oh": 0.8})),
    ("kit.tomMid", "Mid tom", "Tom 2", "kit", 1.8,
     brd("tom_15/center", "t15", [2, 5, 7], {"cl": 1.0, "oh": 0.8})),
    ("kit.tomFloor", "Floor tom", "Floor", "kit", 2.0,
     brd("tom_18/center", "t18", [3, 6, 8], {"cl": 1.0, "oh": 0.8})),
    ("kit.ride", "Ride", "Ride", "kit", 3.0, brd("ride_22/rd", "rd", [3, 7, 10], CLOSE_OH, takes=(1, 2, 3))),
    ("kit.rideBell", "Ride bell", "Bell", "kit", 3.0, brd("ride_22/bl", "rd_bl", [1, 3, 4], CLOSE_OH)),
    ("kit.crash", "Crash", "Crash", "kit", 3.5, brd("crash_17/cr", "cr", [2, 4, 5], CLOSE_OH)),

    # A shaker's takes alternate down and up strokes, so 8ths and 16ths move like a real one.
    ("perc.shaker", "Shaker", "Shaker", "percussion", 0.5, vcsl(STRUCK + "Shaker, Small/", [
        ["Mid_ShakerHighFaster_Down_rr1.wav", "Mid_ShakerHighFaster_Up_rr1.wav",
         "Mid_ShakerHighFaster_Down_rr2.wav", "Mid_ShakerHighFaster_Up_rr2.wav"]])),
    ("perc.shakerLow", "Low shaker", "Shkr lo", "percussion", 0.5, vcsl(STRUCK + "Shaker, Small/", [
        ["Mid_ShakerLowFaster_Down_rr1.wav", "Mid_ShakerLowFaster_Up_rr1.wav",
         "Mid_ShakerLowFaster_Down_rr2.wav", "Mid_ShakerLowFaster_Up_rr2.wav"]])),
    ("perc.shakerLarge", "Large shaker", "Shkr lg", "percussion", 0.6, vcsl(STRUCK + "Shaker, Large/", [
        ["LShaker_Shake1D_rr2_Mid.wav", "LShaker_Shake1U_rr1_Mid.wav",
         "LShaker_Shake1D_rr3_Mid.wav", "LShaker_Shake1U_rr4_Mid.wav"]])),
    ("perc.cabasa", "Cabasa", "Cabasa", "percussion", 0.6, vcsl(STRUCK + "Cabasa/", [
        ["Cabasa1_Rub_v1_rr1_Mid.wav", "Cabasa1_Rub_v1_rr2_Mid.wav"],
        ["Cabasa1_Rub_v2_rr1_Mid.wav", "Cabasa1_Rub_v2_rr2_Mid.wav"]])),
    ("perc.cabasaHit", "Cabasa hit", "Cab hit", "percussion", 0.6, vcsl(STRUCK + "Cabasa/", [
        ["Cabasa1_Hit_rr1_Mid.wav", "Cabasa1_Hit_rr2_Mid.wav"]])),
    ("perc.tambourine", "Tambourine", "Tamb", "percussion", 1.0, vcsl(STRUCK + "Tambourine 1/", [
        ["Tamb1_Hit_v1_rr1_Mid.wav"], ["Tamb1_Hit_v2_rr1_Mid.wav"]])),
    ("perc.tambourineShake", "Tambourine shake", "Tamb shk", "percussion", 0.8, vcsl(STRUCK + "Tambourine 1/", [
        ["Tamb1_Shake_rr1_Mid.wav", "Tamb1_Shake_rr2_Mid.wav"]])),
    ("perc.congaHigh", "Quinto (high conga)", "Quinto", "percussion", 1.0, vcsl(DRUMS + "Conga/", [
        [f"Quinto_HitN_v{v}_rr1_Sum.wav", f"Quinto_HitN_v{v}_rr2_Sum.wav"] for v in (1, 2, 3)])),
    ("perc.conga", "Conga", "Conga", "percussion", 1.0, vcsl(DRUMS + "Conga/", [
        [f"Conga_HitN_v{v}_rr1_Sum.wav", f"Conga_HitN_v{v}_rr2_Sum.wav"] for v in (1, 2, 3)])),
    ("perc.congaMuted", "Conga, muffled", "Cga mute", "percussion", 0.8, vcsl(DRUMS + "Conga/", [
        [f"Conga_HitFM_v{v}_rr1_Sum.wav", f"Conga_HitFM_v{v}_rr2_Sum.wav"] for v in (1, 2)])),
    ("perc.tumba", "Tumba (low conga)", "Tumba", "percussion", 1.2, vcsl(DRUMS + "Conga/", [
        [f"Tumba_HitN_v{v}_rr1_Sum.wav", f"Tumba_HitN_v{v}_rr2_Sum.wav"] for v in (1, 3, 4)])),
    ("perc.bongoHigh", "Bongo, high", "Bongo hi", "percussion", 0.8, vcsl(DRUMS + "Bongos/", [
        [f"BongoH_Hit1_v{v}_rr1_Mid.wav", f"BongoH_Hit1_v{v}_rr2_Mid.wav"] for v in (1, 2, 3)])),
    ("perc.bongoLow", "Bongo, low", "Bongo lo", "percussion", 0.8, vcsl(DRUMS + "Bongos/", [
        [f"BongoL_Hit1_v{v}_rr1_Mid.wav", f"BongoL_Hit1_v{v}_rr2_Mid.wav"] for v in (1, 2, 3)])),
    ("perc.cajonBass", "Cajón, bass", "Cajón lo", "percussion", 0.6, vcsl(STRUCK + "Cajon/", [
        ["Cajon_hit3_p_rr1.wav", "Cajon_hit3_p_rr2.wav"], ["Cajon_hit3_mp_rr1.wav", "Cajon_hit3_mp_rr2.wav"],
        ["Cajon_hit3_f_rr1.wav", "Cajon_hit3_f_rr2.wav"]])),
    ("perc.cajonSlap", "Cajón, slap", "Cajón hi", "percussion", 0.5, vcsl(STRUCK + "Cajon/", [
        ["Cajon_hit1_mp_rr1.wav", "Cajon_hit1_mp_rr2.wav"], ["Cajon_hit1_f_rr1.wav", "Cajon_hit1_f_rr2.wav"],
        ["Cajon_hit1_fff_rr1.wav", "Cajon_hit1_fff_rr2.wav"]])),
    ("perc.claves", "Claves", "Claves", "percussion", 0.6, vcsl(STRUCK + "Claves/", [
        [f"Claves1_Hit_v{v}_rr1_Mid.wav"] for v in (1, 2, 3)])),
    ("perc.woodblock", "Woodblock", "Wood", "percussion", 0.5, vcsl(STRUCK + "Woodblock/", [
        ["wood_click_pp_rr1.wav", "wood_click_pp_rr2.wav"], ["wood_click_mp.wav"],
        ["wood_click_f_rr1.wav", "wood_click_f_rr2.wav"]])),
    ("perc.cowbell", "Cowbell", "Cowbell", "percussion", 1.0, vcsl(STRUCK + "Cowbells/", [
        [f"Cowbell1_Hit_v{v}_rr1_Mid.wav"] for v in (2, 3, 4)])),
    ("perc.cowbellMuted", "Cowbell, muted", "Bell mute", "percussion", 0.5, vcsl(STRUCK + "Cowbells/", [
        [f"Cowbell1_Muted_v{v}_rr1_Mid.wav"] for v in (2, 3)])),
    ("perc.agogoHigh", "Agogô, high", "Agogô hi", "percussion", 1.5, vcsl(STRUCK + "Agogo Bells/", [
        [f"Agogo_High_v{v}_rr1_Mid.wav"] for v in (1, 2, 3)])),
    ("perc.agogoLow", "Agogô, low", "Agogô lo", "percussion", 1.5, vcsl(STRUCK + "Agogo Bells/", [
        [f"Agogo_Low_v{v}_rr1_Mid.wav"] for v in (1, 2)])),
    ("perc.guiro", "Güiro", "Güiro", "percussion", 0.6, vcsl(STRUCK + "Guiro/", [
        ["Guiro_Hit_rr1_Mid.wav", "Guiro_Hit_rr2_Mid.wav"]])),
    ("perc.guiroScrape", "Güiro scrape", "Güiro lg", "percussion", 1.5, vcsl(STRUCK + "Guiro/", [
        ["Guiro_Fast_rr1_Mid.wav"]])),
    ("perc.triangle", "Triangle", "Triangle", "percussion", 2.5, vcsl(STRUCK + "Triangles/", [
        ["Triangle6_Hit_v1_rr1_Mid.wav", "Triangle6_Hit_v1_rr2_Mid.wav"],
        ["Triangle6_Hit_v2_rr1_Mid.wav", "Triangle6_Hit_v2_rr2_Mid.wav"]])),
    ("perc.triangleMuted", "Triangle, muted", "Tri mute", "percussion", 0.5, vcsl(STRUCK + "Triangles/", [
        ["Triangle6_HitM_v1_rr1_Mid.wav", "Triangle6_HitM_v1_rr2_Mid.wav"],
        ["Triangle6_HitM_v2_rr1_Mid.wav", "Triangle6_HitM_v2_rr2_Mid.wav"]])),
    ("perc.sleighBells", "Sleigh bells", "Sleigh", "percussion", 1.2, vcsl(STRUCK + "Sleigh Bells/", [
        ["Sleighbells_Hit_rr1_Mid.wav", "Sleighbells_Hit_rr2_Mid.wav"]])),
    ("perc.clap", "Hand claps", "Claps", "percussion", 0.6, vcsl(STRUCK + "Claps/", [
        ["Clap_rr1.wav", "Clap_rr2.wav", "Clap_rr3.wav", "Clap_rr4.wav"]])),
    ("perc.logHigh", "Log drum, high", "Log hi", "percussion", 0.8, vcsl(STRUCK + "Slit Drum/", [
        [f"LogDrumHi_MedM_v{v}_rr1_Sum.wav"] for v in (1, 2, 3)])),
    ("perc.logLow", "Log drum, low", "Log lo", "percussion", 0.8, vcsl(STRUCK + "Slit Drum/", [
        [f"LogDrumLo_MedM_v{v}_rr1_Sum.wav"] for v in (1, 2, 3)])),
]


def fetch(source, path, cache):
    (repo, sha, prefix) = source
    local = os.path.join(cache, repo.replace("/", "_"), sha, prefix + path)
    if not os.path.exists(local):
        os.makedirs(os.path.dirname(local), exist_ok=True)
        url = f"https://raw.githubusercontent.com/{repo}/{sha}/" + urllib.parse.quote(prefix + path)
        with urllib.request.urlopen(url, timeout=60) as r, open(local + ".part", "wb") as f:
            shutil.copyfileobj(r, f)
        os.replace(local + ".part", local)
    return local


def decode(path):
    """Mono float samples at RATE (a stereo file's channels averaged)."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         check=True, capture_output=True).stdout
    return array.array("f", raw)


def mix(parts):
    n = max(len(s) for s, _ in parts)
    out = [0.0] * n
    for samples, gain in parts:
        for i, x in enumerate(samples):
            out[i] += x * gain
    return out


def trim(samples, longest):
    """From just before the hit to where it has died away (or `longest`), faded out."""
    peak = max(abs(x) for x in samples) or 1
    start = next(i for i, x in enumerate(samples) if abs(x) > peak * 0.02)
    start = max(0, start - RATE // 2000)  # half a millisecond of lead-in
    window = RATE // 100
    end = len(samples)
    for i in range(len(samples) - window, start, -window):
        if max(abs(x) for x in samples[i:i + window]) > peak * 0.001:  # -60 dB
            end = i + window
            break
    end = min(end, start + int(longest * RATE))
    out = samples[start:end]
    fade = min(len(out) // 4, int(0.06 * RATE))
    for k in range(fade):
        out[len(out) - fade + k] *= 0.5 * (1 + math.cos(math.pi * (k + 1) / fade))
    return out


def write_caf(samples, path, scratch):
    pcm = array.array("h", (max(-32767, min(32767, round(x * 32767))) for x in samples))
    tmp = os.path.join(scratch, "tmp.wav")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())
    subprocess.run(["afconvert", "-f", "caff", "-d", "alac", tmp, path], check=True)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--cache", default=os.path.expanduser("~/Library/Caches/ClickPocketSamples"))
    parser.add_argument("--out", default=os.path.join(here, "..", "ClickPocket", "Sounds", "Samples"))
    parser.add_argument("--only", help="Rebuild just these sound ids (comma-separated)")
    args = parser.parse_args()
    only = set(args.only.split(",")) if args.only else None
    os.makedirs(args.out, exist_ok=True)
    manifest_path = os.path.join(args.out, "samples.json")
    entries = {}
    if only and os.path.exists(manifest_path):
        entries = {e["id"]: e for e in json.load(open(manifest_path))["sounds"]}
    scratch = tempfile.mkdtemp()
    try:
        for (sid, name, short, section, longest, layers) in SOUNDS:
            if only and sid not in only:
                continue
            rendered = []
            for layer in layers:
                takes = []
                for take in layer:
                    parts = [(decode(fetch(src, path, args.cache)), gain) for (src, path, gain) in take]
                    takes.append(trim(mix(parts), longest))
                rendered.append(takes)
            peak = max(abs(x) for layer in rendered for take in layer for x in take)
            scale = 0.89 / peak  # -1 dBFS
            files = []
            for li, layer in enumerate(rendered):
                names = []
                for ti, take in enumerate(layer):
                    fname = f"{sid}-v{li + 1}-{ti + 1}.caf"
                    write_caf([x * scale for x in take], os.path.join(args.out, fname), scratch)
                    names.append(fname)
                files.append(names)
            entries[sid] = {"id": sid, "name": name, "short": short, "section": section, "layers": files}
            print(f"{sid}: {len(files)} layers, {sum(len(l) for l in files)} files", file=sys.stderr)
    finally:
        shutil.rmtree(scratch)
    order = [s[0] for s in SOUNDS]
    sounds = sorted(entries.values(), key=lambda e: order.index(e["id"]) if e["id"] in order else len(order))
    sources = [{"name": "Big Rusty Drums by Karoryfer", "license": "CC0-1.0",
                "url": f"https://github.com/{BRD[0]}/tree/{BRD[1]}"},
               {"name": "VCSL (Versilian Community Sample Library)", "license": "CC0-1.0",
                "url": f"https://github.com/{VCSL[0]}/tree/{VCSL[1]}"}]
    with open(manifest_path, "w") as f:
        json.dump({"sources": sources, "sounds": sounds}, f, indent=1, ensure_ascii=False)
        f.write("\n")


if __name__ == "__main__":
    main()
