#!/usr/bin/env python3
"""Builds the app's sampled sounds (ClickPocket/Sounds/Samples) from these libraries:

- Big Rusty Drums by Karoryfer (the current kit, CC0): https://github.com/sfzinstruments/karoryfer.big-rusty-drums
- VCSL, the Versilian Community Sample Library (percussion, CC0): https://github.com/sgossner/VCSL
- Gogodze Phu Vol II by Karoryfer (Tight and Boom bap, CC0)
- Virtuosity Drums by Versilian Studios and Karoryfer (Jazz, Boom bap, Tight's cymbals, CC0)
- MuldjordKit by Lars Muldjord, SFZ port by kinwie (Modern rock, CC BY 4.0)

The app synthesizes the 808 kit (Synth808.swift); --render-808 renders the same recipe here.
The new kits (tight, bap, jazz, modern) are leveled to one shared mix (MIX), so that
switching kit doesn't jump in volume; see build_kit.

All libraries are pinned to a commit below. For each sound it downloads the chosen files, sums the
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


# ---- The drum kits to choose from ----------------------------------------------------------

GOGO = ("sfzinstruments/karoryfer.gogodze-phu-vol-ii", "69a0274cdc39c99c3098cde1bc3789690de86d62", "Samples/")
VIRT = ("sfzinstruments/virtuosity_drums", "9f04cf9a734527edfbb0a4eee1f674e45bbf71bc", "Samples/")
MULD = ("sfzinstruments/DrumGizmo.MuldjordKit", "fc165714974aa843125ce88597f341b31376e1d5",
        "DrumGizmo/MuldjordKit/Samples/")

# id suffix, name, short name
PIECES = [(sid[len("kit."):], name, short) for (sid, name, short, section, _, _) in SOUNDS if section == "kit"]

# The mix every kit follows: how loud each piece's hard hit is, in dB of K-weighted level
# (the loudest 100 ms), relative to the kick at LOUDNESS. One table for all kits, so switching
# kit keeps the balance and the volume.
LOUDNESS = -15.0
MIX = {"kick": 0, "snare": 0, "rimshot": 0, "crossStick": -5, "hatClosed": -7, "hatTight": -8,
       "hatHalf": -6, "hatOpen": -5, "hatPedal": -11, "tomHigh": -1, "tomMid": -1, "tomFloor": -1,
       "ride": -7, "rideBell": -5, "crash": -3}
# A drum's first millisecond or two can stand far above the rest of it. Up to this much of that
# is rounded off (soft_clip), rather than leaving the whole sound under the mix.
CLIP_DB = 6.0
# Where the softer layers may sit under the hard one, in dB.
LAYER_RANGE = {3: [(-18, -9), (-9, -3.5), (0, 0)], 2: [(-12, -5), (0, 0)]}


def gogo(piece, layers, mics, takes=4):
    """Gogodze: piece like 'sc' (snare centre), {mic: gain}; `layers` are its vl numbers."""
    return [[[(GOGO, f"{mic}_mic/{piece}_vl{v}_rr{rr}.wav", gain) for mic, gain in mics.items()]
             for rr in range(1, takes + 1)] for v in layers]


def virt_rr(folder, stem, layers, mics, takes=4):
    """A Virtuosity articulation with round robins, {mic: gain}."""
    return [[[(VIRT, f"{mic}/{folder}/{mic}_{stem}_vl{v}_rr{rr}.flac", gain) for mic, gain in mics.items()]
             for rr in range(1, takes + 1)] for v in layers]


def virt_v(folder, stem, layers, mics):
    """A Virtuosity articulation with many velocity steps and no round robins: `layers` are
    lists of neighbouring steps, played as takes."""
    return [[[(VIRT, f"{mic}/{folder}/{mic}_{stem}_vl{v}.flac", gain) for mic, gain in mics.items()]
             for v in takes] for takes in layers]


def muld(piece, layers, mics):
    """MuldjordKit: `layers` are lists of hit numbers (the files are numbered soft to hard,
    and its SFZ mapping groups them into velocity ranges), {mic: gain}."""
    return [[[(MULD, f"{piece}/{n}-{piece}-{mic}.flac", gain) for mic, gain in mics.items()]
             for n in takes] for takes in layers]


def piece(layers, longest, **kw):
    return dict(layers=layers, longest=longest, **kw)


def layered(a, b, gain):
    """Each take of `a` with the matching take of `b` under it."""
    return [[ta + [(src, path, g * gain) for (src, path, g) in tb] for ta, tb in zip(la, lb)]
            for la, lb in zip(a, b)]


def tight():
    kick = gogo("ks", [2, 4, 6], {"kick": 1.0, "oh": 0.5})
    snare = gogo("sc", [2, 4, 6], {"snare": 1.0, "oh": 0.8})
    stick = gogo("ss", [1, 2, 4], {"snare": 1.0, "oh": 0.8}, takes=3)
    hat = {"oh": 1.0, "snare": 0.35}
    tom = {"oh": 1.0, "kick": 2.0, "snare": 1.2}
    cym = {"oh": 1.0}
    return {
        "kick": piece(kick, 0.6),
        "snare": piece(snare, 0.7),
        "rimshot": piece(layered(gogo("sc", [3, 5, 6], {"snare": 1.0, "oh": 0.8}, takes=3), stick, 0.9), 0.7),
        "crossStick": piece(stick, 0.35),
        "hatClosed": piece(gogo("hc", [1, 2, 4], hat), 0.35),
        "hatTight": piece(gogo("ht", [2, 4, 6], hat), 0.22),
        "hatHalf": piece(gogo("hh", [1, 2, 4], hat), 0.7),
        "hatOpen": piece(gogo("ho", [2, 3, 5], hat, takes=3), 1.3),
        "hatPedal": piece(gogo("hf", [1, 2, 3], hat), 0.3, onset=0.2, highpass=400),
        "tomHigh": piece(gogo("th", [1, 3, 5], tom, takes=3), 0.9),
        "tomMid": piece(gogo("tm", [1, 3, 5], tom, takes=3), 1.0),
        "tomFloor": piece(gogo("tl", [1, 3, 5], tom, takes=3), 1.2),
        "ride": piece(virt_rr("ride", "ride_ride", [1, 2, 3], cym), 1.8, decay=0.7),
        "rideBell": piece(virt_rr("ride", "ride_bell", [1, 2, 3], cym, takes=3), 1.5, decay=0.6),
        "crash": piece(virt_rr("crash", "crash_crash", [1, 2, 3], cym), 2.0, decay=0.65),
    }


def jazz():
    cym = {"oh": 1.0}
    hat = {"oh": 1.0, "snaremic": 0.35}
    tom = {"oh": 1.0, "mid": 0.5}
    snare = {"snaremic": 1.0, "oh": 0.8}
    toms = [[3, 4, 5], [8, 9, 10], [13, 14, 15]]
    closed = virt_rr("hh", "hh_closed", [1, 2, 4], hat)
    high = virt_v("htom", "htom_center", toms, tom)
    return {
        "kick": piece(virt_rr("kick", "kick_snoff", [2, 3, 4], {"kickmic": 1.0, "oh": 0.7}), 1.0),
        "snare": piece(virt_v("snare", "snare_center", [[9, 10, 11, 12], [21, 22, 23, 24], [31, 32, 33, 34]], snare), 1.0),
        "rimshot": piece(virt_v("snare", "snare_rimshot", [[2, 3, 4], [6, 7, 8], [10, 11, 12]], snare), 1.0),
        "crossStick": piece(virt_v("snare", "snare_crossstick", [[3, 4, 5], [8, 9, 10], [13, 14, 15]], snare), 0.5),
        "hatClosed": piece(closed, 0.5),
        "hatTight": piece(closed, 0.16, decay=0.03),
        "hatHalf": piece(virt_rr("hh", "hh_half", [1, 2, 4], hat), 1.0),
        "hatOpen": piece(virt_rr("hh", "hh_open", [1, 2, 4], hat, takes=3), 1.8),
        "hatPedal": piece(virt_rr("hh", "hh_pedal", [1, 2, 3], hat), 0.4, onset=0.2, highpass=400),
        "tomHigh": piece(high, 1.3),
        "tomMid": piece(high, 1.5, tune=-3.5),
        "tomFloor": piece(virt_v("ltom", "ltom_center", toms, tom), 1.7),
        "ride": piece(virt_rr("ride", "ride_ride", [1, 2, 3], cym), 2.8),
        "rideBell": piece(virt_rr("ride", "ride_bell", [1, 2, 3], cym, takes=3), 2.5),
        "crash": piece(virt_rr("crash", "crash_crash", [1, 2, 3], cym), 3.0),
    }


def modern():
    room = {"OHL": 0.35, "OHR": 0.35}
    hat = {"Hihat": 1.0, "OHL": 0.3, "OHR": 0.3}
    cym = {"OHL": 1.0, "OHR": 1.0}
    snare_mics = {"Snare_top": 1.0, "Snare_bottom": -0.6, **room}  # the bottom mic is out of phase
    snare = muld("Snare", [[12, 13, 14, 15], [25, 26, 27, 28], [52, 53, 54, 55]], snare_mics)
    # MuldjordKit's nearest thing, SnareRest, is low and rings on: not a cross-stick click.
    stick = virt_v("snare", "snare_crossstick", [[3, 4, 5], [8, 9, 10], [13, 14, 15]], {"snaremic": 1.0, "oh": 0.8})
    closed = muld("HihatClosed", [[6, 7, 8, 9], [11, 12, 13, 14], [16, 17, 18, 19]], hat)
    open_ = muld("HihatOpen", [[4, 5, 6], [8, 9, 7], [11, 12, 13]], hat)

    def tom(n):
        return muld(f"Tom{n}", [[3, 4], [5, 6], [7, 8, 9]], {f"Tom{n}": 1.0, **room})

    return {
        "kick": piece(muld("KdrumR", [[4, 5, 6, 7], [12, 13, 14, 15], [21, 22, 23, 24]], {"KdrumR": 1.0, **room}), 0.9),
        "snare": piece(snare, 1.0, bright=2.0),
        # No rimshot was recorded: the snare with a cross-stick's click on top of it.
        "rimshot": piece(layered([l[:3] for l in snare], stick, 0.5), 1.0, bright=2.0),
        "crossStick": piece(stick, 0.5),
        "hatClosed": piece(closed, 0.45),
        "hatTight": piece(closed, 0.16, decay=0.03),
        "hatHalf": piece(open_, 0.8, decay=0.2),
        "hatOpen": piece(open_, 1.8),
        "hatPedal": piece(closed, 0.2, decay=0.04, tune=-1.0, lowpass=9000),
        "tomHigh": piece(tom(1), 1.3),
        "tomMid": piece(tom(2), 1.5),
        "tomFloor": piece(tom(4), 1.8),
        "ride": piece(muld("RideR", [[2, 3], [5, 6], [7, 8]], {"RideR": 1.0, "OHL": 0.5, "OHR": 0.5}), 2.8),
        "rideBell": piece(muld("RideRBell", [[3, 4], [5, 6], [7, 8]], {"RideR": 1.0, "OHL": 0.5, "OHR": 0.5}), 2.5),
        "crash": piece(muld("CrashL", [[3, 4], [5, 6], [7, 8]], cym), 3.0),
    }


def bap():
    """Boom bap: drums from the CC0 libraries, played through an imitation of a 12-bit
    sampler (see sampler), pitched down and cut short."""
    T, J = tight(), jazz()

    def two(p):
        return [l[:2] for l in p["layers"]]

    def old(layers, longest, tune, drive=1.6, decay=None, rate=26_040, lowpass=11_000, highpass=None,
            onset=None):
        return piece(layers, longest, tune=tune, decay=decay, highpass=highpass, onset=onset,
                     sampler=dict(drive=drive, rate=rate, lowpass=lowpass))

    return {
        "kick": old(two(J["kick"]), 0.6, -3, drive=2.2, decay=0.2, lowpass=8000),
        "snare": old(two(T["snare"]), 0.5, -3, drive=2.0, decay=0.14),
        "rimshot": old(two(T["rimshot"]), 0.5, -2, drive=2.0, decay=0.13),
        "crossStick": old(two(T["crossStick"]), 0.25, -2),
        "hatClosed": old(two(T["hatClosed"]), 0.22, -2, highpass=500),
        "hatTight": old(two(T["hatTight"]), 0.14, -2, highpass=500),
        "hatHalf": old(two(T["hatHalf"]), 0.45, -2, highpass=500),
        "hatOpen": old(two(T["hatOpen"]), 0.8, -2, highpass=500),
        "hatPedal": old(two(T["hatPedal"]), 0.18, -2, highpass=500, onset=0.2),
        "tomHigh": old(two(J["tomHigh"]), 0.6, -3, decay=0.22),
        "tomMid": old(two(J["tomHigh"]), 0.7, -6.5, decay=0.25),
        "tomFloor": old(two(J["tomFloor"]), 0.8, -4, decay=0.3),
        "ride": old(two(J["ride"]), 1.3, -2, drive=1.2, decay=0.5, highpass=300),
        "rideBell": old(two(J["rideBell"]), 1.1, -2, drive=1.2, decay=0.45, highpass=300),
        "crash": old(two(J["crash"]), 1.6, -2, drive=1.2, decay=0.55, highpass=300),
    }


KITS = [("tight", "Tight", tight), ("bap", "Boom bap", bap), ("jazz", "Jazz", jazz),
        ("modern", "Modern rock", modern), ("808", "808", None)]

# Pieces that aren't that drum, recorded in that kit's library: (piece, from, how), for the
# manifest and the listening page.
BORROWED = {
    "tight": [("rimshot", "Gogodze Phu Vol II", "centre and cross-stick hits together"),
              ("ride", "Virtuosity Drums", "shortened"), ("rideBell", "Virtuosity Drums", "shortened"),
              ("crash", "Virtuosity Drums", "shortened")],
    "bap": [(p, "Virtuosity Drums", "through the sampler")
            for p in ("kick", "tomHigh", "tomFloor", "ride", "rideBell", "crash")]
    + [(p, "Gogodze Phu Vol II", "through the sampler")
       for p in ("snare", "crossStick", "hatClosed", "hatTight", "hatHalf", "hatOpen", "hatPedal")]
    + [("rimshot", "Gogodze Phu Vol II", "centre and cross-stick together, through the sampler"),
       ("tomMid", "Virtuosity Drums", "high tom tuned down, through the sampler")],
    "jazz": [("tomMid", "Virtuosity Drums", "high tom tuned down 3.5 semitones"),
             ("hatTight", "Virtuosity Drums", "closed hi-hat, shortened")],
    "modern": [("rimshot", "MuldjordKit", "snare, with a Virtuosity Drums cross-stick on top"),
               ("crossStick", "Virtuosity Drums", "cross-stick"),
               ("hatTight", "MuldjordKit", "closed hi-hat, shortened"),
               ("hatHalf", "MuldjordKit", "open hi-hat, shortened"),
               ("hatPedal", "MuldjordKit", "closed hi-hat, shortened and darkened")],
    "808": [("rimshot", "808", "rim with a little snare"), ("crossStick", "808", "rim"),
            ("ride", "808", "cymbal"), ("rideBell", "808", "cowbell")],
}


def onepole(samples, cutoff, high=False):
    a = math.exp(-2 * math.pi * cutoff / RATE)
    y, out = 0.0, []
    for x in samples:
        y = (1 - a) * x + a * y
        out.append(x - y if high else y)
    return out


def sampler(samples, drive, rate, lowpass):
    """An old drum machine's sampler: a bit of saturation, 12 bits at a low sample rate, and
    playback that holds each sample, then a gentle low-pass."""
    peak = max(abs(x) for x in samples) or 1
    low = onepole(onepole(samples, rate * 0.45), rate * 0.45)
    held, out, acc = 0.0, [], 1.0
    for x in low:
        acc += rate / RATE
        if acc >= 1:
            acc -= 1
            y = math.tanh(drive * x / peak) / math.tanh(drive)
            held = round(y * 2047) / 2047 * peak
        out.append(held)
    return onepole(onepole(out, lowpass), lowpass)


def loudness(samples):
    """The loudest 100 ms, K-weighted (ITU-R BS.1770's two filters at 48 kHz), in dB."""
    def biquad(x, b0, b1, b2, a1, a2):
        x1 = x2 = y1 = y2 = 0.0
        out = []
        for v in x:
            y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2, x1, y2, y1 = x1, v, y1, y
            out.append(y)
        return out

    k = biquad(samples, 1.53512485958697, -2.69169618940638, 1.19839281085285,
               -1.69065929318241, 0.73248077421585)
    k = biquad(k, 1.0, -2.0, 1.0, -1.99004745483398, 0.99007225036621)
    total = [0.0]
    for v in k:
        total.append(total[-1] + v * v)
    window, hop = RATE // 10, RATE // 100
    best = max(total[min(i + window, len(k))] - total[i] for i in range(0, max(1, len(k)), hop))
    return 10 * math.log10(best / window + 1e-20)


def tidy(samples, longest, decay, onset=None):
    """trim(), plus for the new kits: no offset, a short fade-in, and with `decay` an
    exponential fall (time constant in seconds) to shorten a ringing sound. With `onset` it
    starts where the sound first passes that share of its peak, not at the first faint noise
    (a pedalled hi-hat's foot moves before it sounds)."""
    samples = onepole(samples, 20, high=True)
    if onset:
        peak = max(abs(x) for x in samples)
        first = next(i for i, x in enumerate(samples) if abs(x) > peak * onset)
        samples = samples[max(0, first - RATE // 500):]
        samples[:RATE // 500] = [x * k / (RATE // 500) for k, x in enumerate(samples[:RATE // 500])]
    out = trim(samples, longest)
    if decay:
        hold = int(0.01 * RATE)
        out = [x * math.exp(-max(0, i - hold) / (decay * RATE)) for i, x in enumerate(out)]
        out = trim(out, longest)
    for k in range(min(len(out), RATE * 3 // 10000)):
        out[k] *= k / (RATE * 3 // 10000)
    return out


def render_take(take, spec, cache):
    ratio = 2 ** (spec.get("tune", 0) / 12)
    out = mix([(decode(fetch(src, path, cache), ratio), gain) for (src, path, gain) in take])
    if spec.get("highpass"):
        out = onepole(onepole(out, spec["highpass"], high=True), spec["highpass"], high=True)
    if spec.get("lowpass"):
        out = onepole(onepole(out, spec["lowpass"]), spec["lowpass"])
    if spec.get("bright"):
        # A raw close-miked snare is mostly its low ring: lift what's above 2.5 kHz.
        out = [x + spec["bright"] * h for x, h in zip(out, onepole(out, 2500, high=True))]
    out = tidy(out, spec["longest"], spec.get("decay"), spec.get("onset"))
    if spec.get("sampler"):
        out = tidy(sampler(out, **spec["sampler"]), spec["longest"], None)
    return out


def level(name, layers):
    """One gain for the whole sound puts its hard layer where MIX says; a softer layer whose
    own level falls outside LAYER_RANGE is moved to the nearer end. Returns the layers and how
    far under MIX it had to stay (dB) so that nothing clips."""
    loud = [sum(loudness(t) for t in layer) / len(layer) for layer in layers]
    hard = loud[-1]
    out = []
    for li, layer in enumerate(layers):
        low, high = LAYER_RANGE[len(layers)][li]
        move = min(max(loud[li] - hard, low), high) - (loud[li] - hard)
        gains = []
        for t in layer:
            # Takes are pulled within 1.5 dB of their layer's level.
            own = loudness(t) - loud[li]
            gains.append(10 ** ((move + min(max(own, -1.5), 1.5) - own) / 20))
        out.append([[x * g for x in t] for t, g in zip(layer, gains)])
    scale = 10 ** ((LOUDNESS + MIX[name] - hard) / 20)
    peak = max(abs(x) for layer in out for t in layer for x in t) * scale
    short = 0.0
    limit = 0.89 * 10 ** (CLIP_DB / 20)
    if peak > limit:
        short = 20 * math.log10(peak / limit)
        scale *= limit / peak
    return [[soft_clip([x * scale for x in t]) for t in layer] for layer in out], short


def soft_clip(samples, knee=0.6, ceiling=0.89):
    """Untouched below `knee`; above it, bent so that nothing passes `ceiling`."""
    room = ceiling - knee
    return [x if abs(x) <= knee else math.copysign(knee + room * math.tanh((abs(x) - knee) / room), x)
            for x in samples]


def build_kit(kit, spec, args, scratch):
    entries = []
    for (name, title, short) in PIECES:
        sid = f"{kit}.{name}"
        if args.only and sid not in args.only:
            continue
        layers = [[render_take(t, spec[name], args.cache) for t in layer] for layer in spec[name]["layers"]]
        layers, under = level(name, layers)
        files = []
        for li, layer in enumerate(layers):
            names = []
            for ti, take in enumerate(layer):
                fname = f"{sid}-v{li + 1}-{ti + 1}.caf"
                write_caf(take, os.path.join(args.out, fname), scratch)
                names.append(fname)
            files.append(names)
        entries.append({"id": sid, "name": title, "short": short, "section": "kit", "layers": files})
        note = f", {under:.1f} dB under the mix (peak)" if under else ""
        print(f"{sid}: {len(files)} layers, {sum(len(l) for l in files)} files{note}", file=sys.stderr)
    return entries


# ---- The 808, synthesized: the same recipe as ClickPocket/Sounds/Synth808.swift -------------

METAL = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]


class Noise:
    """Synth.swift's seeded white noise."""
    def __init__(self):
        self.state = 0x12345678

    def next(self):
        self.state = (self.state * 1_664_525 + 1_013_904_223) & 0xFFFFFFFF
        return self.state / 0xFFFFFFFF * 2 - 1


class HighPass:
    """Synth.swift's one-pole high-pass."""
    def __init__(self, cutoff):
        rc = 1 / (2 * math.pi * cutoff)
        self.a = rc / (rc + 1 / RATE)
        self.x = self.y = 0.0

    def process(self, x):
        self.y = self.a * (self.y + x - self.x)
        self.x = x
        return self.y


class BandPass:
    """A biquad band-pass (RBJ cookbook, 0 dB at the centre)."""
    def __init__(self, f, q):
        w = 2 * math.pi * f / RATE
        alpha = math.sin(w) / (2 * q)
        self.b0 = alpha / (1 + alpha)
        self.a1 = -2 * math.cos(w) / (1 + alpha)
        self.a2 = (1 - alpha) / (1 + alpha)
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0

    def process(self, x):
        y = self.b0 * (x - self.x2) - self.a1 * self.y1 - self.a2 * self.y2
        self.x2, self.x1, self.y2, self.y1 = self.x1, x, self.y1, y
        return y


def square(f, t):
    """A square wave with its two jumps a period smoothed over a sample each side (PolyBLEP),
    which takes most of the aliasing out."""
    phase, step = f * t % 1, f / RATE

    def blep(p):
        if p < step:
            x = p / step
            return x + x - x * x - 1
        if p > 1 - step:
            x = (p - 1) / step
            return x * x + x + x + 1
        return 0.0
    return (1.0 if phase < 0.5 else -1.0) + blep(phase) - blep((phase + 0.5) % 1)


def sine(f, t):
    return math.sin(2 * math.pi * f * t)


def make(seconds, f):
    """`seconds` of f(t) with a 0.8 ms fade-in, a 30 ms fade-out and its peak at 1."""
    n = int(seconds * RATE)
    out = [f(i / RATE) * min(1, i / RATE / 0.0008) * min(1, (n - i) / (0.03 * RATE)) for i in range(n)]
    top = max(abs(x) for x in out)
    return [x / top for x in out]


def kick808():
    phase = [0.0]

    def f(t):
        phase[0] += 2 * math.pi * (50 + 90 * math.exp(-t / 0.012)) / RATE
        return math.sin(phase[0]) * math.exp(-t / 0.42) + 0.15 * sine(1500, t) * math.exp(-t / 0.0015)
    return make(1.4, f)


def snare808():
    noise, hp = Noise(), HighPass(1800)

    def f(t):
        body = sine(180, t) * math.exp(-t / 0.075) + 0.6 * sine(331, t) * math.exp(-t / 0.05)
        return 0.7 * body + 0.8 * hp.process(noise.next()) * math.exp(-t / 0.085)
    return make(0.4, f)


def rim808():
    hp = HighPass(400)

    def f(t):
        x = sine(1667, t) * math.exp(-t / 0.007) + 0.8 * sine(455, t) * math.exp(-t / 0.006)
        return hp.process(math.tanh(2.5 * x))
    return make(0.07, f)


def rimshot808():
    rim, snare = rim808(), snare808()
    mixed = [(rim[i] if i < len(rim) else 0) + 0.45 * x for i, x in enumerate(snare)]
    top = max(abs(x) for x in mixed)
    return [x / top for x in mixed]


def metal808(seconds, decay, band=10_000, cutoff=7_000):
    bp, hp1, hp2 = BandPass(band, 1.0), HighPass(cutoff), HighPass(cutoff)

    def f(t):
        x = sum(square(q * 1.7, t) for q in METAL) / 6
        return hp2.process(hp1.process(bp.process(x))) * math.exp(-t / decay)
    return make(seconds, f)


def cymbal808(seconds, decay):
    low, high = BandPass(3440, 1.5), BandPass(9000, 0.8)
    hp1, hp2, noise = HighPass(2500), HighPass(6000), Noise()

    def f(t):
        x = sum(square(q * 1.7, t) for q in METAL) / 6
        a = hp1.process(low.process(x)) * math.exp(-t / decay)
        b = hp2.process(high.process(x + 0.25 * noise.next())) * math.exp(-t / (decay * 0.7))
        return a + 1.4 * b
    return make(seconds, f)


def tom808(pitch, seconds, decay):
    phase, noise = [0.0], Noise()

    def f(t):
        phase[0] += 2 * math.pi * pitch * (1 + 0.35 * math.exp(-t / 0.035)) / RATE
        return math.sin(phase[0]) * math.exp(-t / decay) + 0.06 * noise.next() * math.exp(-t / 0.03)
    return make(seconds, f)


def cowbell808():
    bp = BandPass(880, 1.4)

    def f(t):
        x = square(540, t) + square(800, t)
        return bp.process(x) * (0.6 * math.exp(-t / 0.035) + 0.4 * math.exp(-t / 0.3))
    return make(0.9, f)


SYNTH_808 = {
    "kick": kick808, "snare": snare808, "rimshot": rimshot808, "crossStick": rim808,
    "hatClosed": lambda: metal808(0.2, 0.04), "hatTight": lambda: metal808(0.1, 0.018),
    "hatHalf": lambda: metal808(0.6, 0.14), "hatOpen": lambda: metal808(1.2, 0.35),
    "hatPedal": lambda: metal808(0.12, 0.025, band=8_000, cutoff=5_000),
    "tomHigh": lambda: tom808(200, 0.6, 0.15), "tomMid": lambda: tom808(145, 0.75, 0.19),
    "tomFloor": lambda: tom808(100, 0.9, 0.24),
    "ride": lambda: cymbal808(1.8, 0.55), "rideBell": cowbell808, "crash": lambda: cymbal808(2.6, 0.85),
}
# Each sound's peak (make() leaves it at 1). Measured once, so that the 808 sits in the same
# MIX as the sampled kits, and written down so the Swift port needs no measuring. After
# changing a recipe, set its value to None to measure it again.
PEAK_808 = {"kick": 0.407, "snare": 0.618, "rimshot": 0.89, "crossStick": 0.517, "hatClosed": 0.315,
            "hatTight": 0.392, "hatHalf": 0.285, "hatOpen": 0.319, "hatPedal": 0.227, "tomHigh": 0.324,
            "tomMid": 0.312, "tomFloor": 0.317, "ride": 0.232, "rideBell": 0.338, "crash": 0.361}


def render_808(folder, scratch):
    os.makedirs(folder, exist_ok=True)
    for name, render in SYNTH_808.items():
        samples = render()
        peak = PEAK_808[name]
        if peak is None:
            peak = min(0.89, 10 ** ((LOUDNESS + MIX[name] - loudness(samples)) / 20))
        print(f"808.{name}: peak {peak:.3f}", file=sys.stderr)
        write_caf([x * peak for x in samples], os.path.join(folder, f"808.{name}.caf"), scratch)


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


def decode(path, ratio=1):
    """Mono float samples at RATE (a stereo file's channels averaged), with `ratio` tuned to
    that many times its pitch, like a tape."""
    tune = [] if ratio == 1 else ["-af", f"aresample={RATE},asetrate={round(RATE * ratio)},aresample={RATE}"]
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, *tune, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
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
    parser.add_argument("--render-808", metavar="FOLDER", help="Also write the synthesized 808 kit there")
    args = parser.parse_args()
    args.only = only = set(args.only.split(",")) if args.only else None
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
        for (kit, _, spec) in KITS:
            if spec:
                for e in build_kit(kit, spec(), args, scratch):
                    entries[e["id"]] = e
        if args.render_808:
            render_808(args.render_808, scratch)
    finally:
        shutil.rmtree(scratch)
    order = [s[0] for s in SOUNDS] + [f"{kit}.{p[0]}" for (kit, _, _) in KITS for p in PIECES]
    sounds = sorted(entries.values(), key=lambda e: order.index(e["id"]) if e["id"] in order else len(order))
    sources = [{"name": "Big Rusty Drums by Karoryfer", "license": "CC0-1.0",
                "url": f"https://github.com/{BRD[0]}/tree/{BRD[1]}"},
               {"name": "VCSL (Versilian Community Sample Library)", "license": "CC0-1.0",
                "url": f"https://github.com/{VCSL[0]}/tree/{VCSL[1]}"},
               {"name": "Gogodze Phu Vol II by Karoryfer", "license": "CC0-1.0",
                "url": f"https://github.com/{GOGO[0]}/tree/{GOGO[1]}"},
               {"name": "Virtuosity Drums by Versilian Studios and Karoryfer", "license": "CC0-1.0",
                "url": f"https://github.com/{VIRT[0]}/tree/{VIRT[1]}"},
               {"name": "MuldjordKit by Lars Muldjord, SFZ port by kinwie (mixed to mono, cut and leveled)",
                "license": "CC-BY-4.0", "url": f"https://github.com/{MULD[0]}/tree/{MULD[1]}"}]
    kits = [{"id": kit, "name": name,
             "borrowed": [{"sound": p, "from": origin, "how": how} for (p, origin, how) in BORROWED[kit]]}
            for (kit, name, _) in KITS]
    with open(manifest_path, "w") as f:
        json.dump({"sources": sources, "kits": kits, "sounds": sounds}, f, indent=1, ensure_ascii=False)
        f.write("\n")


if __name__ == "__main__":
    main()
