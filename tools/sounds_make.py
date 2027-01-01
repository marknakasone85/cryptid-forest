#!/usr/bin/env python3
"""Cuts and mixes the recorded sounds in the game (art/sounds.bin) from free recordings (sounds/CREDITS.md says whose).
Not needed to play or change the game: only to change a sound.

    ~/voice-tools/venv/bin/python -I tools/sounds_make.py [--wav=FOLDER]

Needs the recordings in sound_originals/ (not in the repository: CREDITS.md has the links), ffmpeg, and numpy + soundfile.

A sound's name is what the game asks Sfx for: "owl" replaces the made-up owl, "bear/roar" is only for a bear. _1, _2...
are different takes, and the game picks one. A monster is several animals at once, slowed down (bigger) or sped up (smaller)."""
import os, subprocess, sys, tempfile
import concurrent.futures as cf
import numpy as np, soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from pack import pack

O = os.path.join(ROOT, "sound_originals") + "/"
RATE = 32000
N, L, E1, E2, M, B, D, S = ("nps/", "oga/", "oga/x/80-CC0-creature-SFX_0/", "oga/x/80-CC0-creature-sfx-2/", "oga/x/monster_sfx_pack/monster_sfx_pack/",
    "oga/x/mob/Monsters or Beasts/", "shared/doors/", "shared/steps/")
BEAR1, BEAR2, CUBS = "oga/x/bear/ogg/bear_01.ogg", "oga/x/bear/ogg/bear_02.ogg", N + "nri-BearwithCubsDENA.mp3"
CHASE, PACK, WOLF = N + "nri-CoyotesChaseGRSA.mp3", N + "yell-Coyotes.mp3", N + "nri-WolfDENA.mp3"
ELK1, ELK2, FOX = N + "yell-ElkBugle1.mp3", N + "yell-ElkBugle2.mp3", N + "yell-YELLMJ23200837redfox.mp3"
SN1, SN2, SN3, SN5, SNA = L + "monster-snarls_0.ogg", L + "monster-snarls-2_0.ogg", L + "monsters-snarls-3_0.ogg", L + "monster-snarl-5.ogg", L + "monster-snarl-attack.ogg"
DEEP = L + "monster_roar.wav"


# a layer: file, from, to (seconds; 0 = the end), half tones up or down (speed goes with it), loudness, starts at
def a(f, t0=0.0, t1=0.0, tone=0.0, vol=1.0, at=0.0):
    return (f, t0, t1, tone, vol, at)


def snort(length, low, high, seed):
    """A deer's alarm: a hard puff of air through the nose. (No free recording of one.)"""
    rng = np.random.default_rng(seed)
    n = int(length * RATE)
    t = np.arange(n) / RATE
    X = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / RATE)
    X *= np.exp(-((np.log2(np.maximum(f, 20)) - np.log2((low * high) ** 0.5)) / (0.5 * np.log2(high / low))) ** 2)
    x = np.fft.irfft(X, n)
    x = x / np.abs(x).max() * np.minimum(t / 0.012, 1) * np.exp(-t * 9.0) * (1 + 0.5 * np.sin(2 * np.pi * 47 * t))
    return x


SOUNDS = {
    # ---------------- animals
    "bear/roar": [[a(BEAR2, tone=-3), a(B + "Beast Growl 3.wav", 0, 1.6, 0, 0.35)], [a(BEAR1, tone=-4), a(B + "Beast Growl 2.wav", 0, 1.6, -2, 0.35)], [a(BEAR2, tone=-1.5), a(BEAR1, tone=-5, vol=0.6, at=0.25)]],
    "bear/growl": [[a(CUBS, 0.35, 2.15, -7), a(B + "Beast Growl 5.wav", 0.2, 2.4, 0, 0.6)], [a(CUBS, 3.05, 4.05, -8), a(B + "Beast Growl 4.wav", 0.2, 2.2, 1, 0.6)]],
    "bear/shriek": [[a(BEAR1, tone=0), a(CUBS, 3.05, 4.05, -3, 0.5, 0.1)], [a(BEAR2, tone=1)]],
    "bear/death": [[a(BEAR2, tone=-6), a(B + "Dieing Beast.wav", tone=-5, vol=0.7, at=0.5)]],
    "coyote/howl": [[a(CHASE, 0.3, 2.9)], [a(CHASE, 8.1, 11.0)], [a(PACK, 14.5, 20.5)], [a(PACK, 61.0, 66.5)]],
    "coyote/growl": [[a(SNA, 0.1, 1.15, 5, 0.8)], [a(SNA, 5.15, 6.0, 6, 0.8)], [a(E1 + "barking_01.ogg", tone=2)], [a(E1 + "barking_01.ogg", tone=4), a(E1 + "barking_01.ogg", tone=3, at=0.3)]],
    "coyote/shriek": [[a(FOX, 0.65, 1.15, 6), a(FOX, 4.15, 4.6, 7, 0.8, 0.3)], [a(FOX, 7.6, 8.1, 7), a(FOX, 2.35, 2.75, 8, 0.8, 0.28)]],
    "coyote/death": [[a(FOX, 0.65, 1.15, 5), a(FOX, 2.35, 2.75, 3, 0.7, 0.4)]],
    "bobcat/hiss": [[a(SNA, 3.35, 4.25, 7), a(E2 + "attack_04.ogg", vol=0.5)], [a(SNA, 6.75, 7.75, 7), a(E1 + "monster_01.ogg", tone=2, vol=0.4)]],
    "bobcat/growl": [[a(SNA, 1.65, 2.85, 6)], [a(SN2, 0.35, 1.25, 7)]],
    "bobcat/shriek": [[a(B + "Spirit Shout.wav", tone=5, vol=0.8), a(SNA, 8.75, 9.85, 8)], [a(SNA, 10.65, 11.85, 8), a(B + "Pixie.wav", tone=-1, vol=0.5)]],
    "bobcat/death": [[a(SNA, 12.65, 13.9, 5)]],
    "bladenboro/growl": [[a(SN2, 1.5, 4.25, -4)], [a(SN2, 4.5, 5.75, -5), a(B + "Beast Growl 5.wav", 0.2, 1.8, 2, 0.4)]],
    "bladenboro/hiss": [[a(SNA, 3.35, 4.25, -1), a(B + "Beast Growl 1.wav", vol=0.5)], [a(SNA, 14.25, 15.65, 0), a(E1 + "monster_01.ogg", tone=-4, vol=0.4)]],
    "bladenboro/shriek": [[a(B + "Spirit Shout.wav", tone=1), a(SNA, 16.45, 17.65, 1, 0.6)], [a(ELK1, 2.9, 5.0, 3, 0.7), a(SNA, 10.65, 11.85, 0)]],
    "bladenboro/death": [[a(SN2, 1.5, 4.25, -6), a(B + "Spirit Shout.wav", tone=-3, vol=0.5)]],
    "deer/snort": [[("snort", 0.42, 900, 5200, 1)], [("snort", 0.36, 1100, 6000, 2)], [("snort", 0.3, 800, 4600, 3), ("snort", 0.34, 1000, 5400, 4, 0.34)]],
    "deer/shriek": [[a(CUBS, 3.05, 4.05, 5)], [a(CUBS, 4.35, 5.05, 5)]],
    "deer/death": [[a(CUBS, 3.05, 4.05, 3)]],
    "squirrel/chirp": [[a(N + "nri-SquirrelYELL.mp3", 0.2, 1.3, 0, 0.7)], [a(N + "yell-YELLSGYredsquirrel2004320.mp3", 2.3, 3.5)], [a(N + "yell-YELLSGYredsquirrel2004320.mp3", 8.0, 9.0, 1)]],
    "squirrel/snort": [[a(N + "yell-YELLSGYredsquirrel2004320.mp3", 2.3, 2.7, 3)]],
    "squirrel/shriek": [[a(N + "yell-YELLSGYredsquirrel2004320.mp3", 9.0, 9.6, 5)]],
    "squirrel/death": [[a(N + "yell-YELLSGYredsquirrel2004320.mp3", 8.0, 8.35, 2)]],
    # ---------------- monsters
    "bigfoot/roar": [[a(SN1, 0.15, 3.45, -5), a(BEAR2, tone=-8, vol=0.7), a(DEEP, 0.3, 3.5, 2, 0.5)], [a(SN1, 9.7, 12.8, -6), a(BEAR1, tone=-9, vol=0.7, at=0.2), a(DEEP, 0.3, 3.5, 0, 0.5)]],
    "bigfoot/growl": [[a(SN1, 4.95, 8.75, -7)], [a(SN1, 0.15, 3.45, -9), a(B + "Beast Growl 4.wav", vol=0.4)]],
    "bigfoot/howl": [[a(WOLF, 0.15, 7.0, -7), a(SN1, 9.7, 12.8, -8, 0.25, 0.3)], [a(WOLF, 0.15, 5.5, -5), a(ELK2, 1.95, 5.1, -12, 0.3, 0.4)]],
    "bigfoot/shriek": [[a(SN3, 2.85, 5.15, -7), a(BEAR1, tone=-6, vol=0.6)], [a(SN3, 9.45, 11.05, -6), a(BEAR2, tone=-5, vol=0.6)]],
    "bigfoot/death": [[a(SN1, 9.7, 12.8, -9), a(BEAR2, tone=-11, vol=0.7, at=0.5)]],
    "wendigo/shriek": [[a(ELK1, 2.8, 5.7, -2), a(SN3, 6.15, 8.75, -3, 0.55)], [a(ELK2, 1.95, 5.1, -3), a(SN3, 12.15, 14.95, -4, 0.5)], [a(ELK1, 2.8, 5.7, 1, 0.9), a(B + "Spirit Shout.wav", tone=-4, vol=0.6, at=0.15)]],
    "wendigo/howl": [[a(ELK2, 12.8, 16.3, -5), a(WOLF, 0.15, 6.0, -9, 0.6)], [a(ELK1, 2.8, 5.7, -7), a(WOLF, 0.15, 5.0, -4, 0.5, 0.3)]],
    "wendigo/growl": [[a(SN5, 3.95, 5.75, -7)], [a(SN5, 6.25, 8.05, -8), a(E2 + "snore_02.ogg", tone=-7, vol=0.5)]],
    "wendigo/death": [[a(ELK1, 2.8, 5.7, -9), a(SN3, 2.85, 5.15, -8, 0.7)]],
    "chupacabra/hiss": [[a(SN5, 0.25, 1.65, 3, 0.7), a(E1 + "monster_01.ogg", vol=0.8)], [a(SN5, 1.95, 3.55, 4, 0.7), a(E2 + "monster_19.ogg", vol=0.8)]],
    "chupacabra/growl": [[a(SN5, 8.85, 10.25, 2)], [a(SN5, 10.95, 12.45, 3)]],
    "chupacabra/shriek": [[a(SNA, 8.75, 9.85, 4), a(FOX, 0.65, 1.15, 2, 0.8)], [a(SNA, 16.45, 17.65, 4), a(FOX, 7.6, 8.1, 1, 0.8)]],
    "chupacabra/death": [[a(SN5, 15.05, 16.65, 1), a(FOX, 2.35, 2.75, -2, 0.7, 0.3)]],
    "hidebehind/growl": [[a(SN3, 0.25, 1.95, -3)], [a(E2 + "monster_20.ogg", tone=-2), a(SN3, 15.55, 17.25, -4, 0.6)]],
    "hidebehind/shriek": [[a(SN3, 2.85, 5.15, 2), a(ELK2, 1.95, 5.1, 4, 0.5)]],
    "hidebehind/death": [[a(SN3, 6.15, 8.75, -2), a(ELK2, 1.95, 5.1, -1, 0.4)]],
    "tailypo/growl": [[a(SN2, 0.35, 1.25, 8)], [a(SN2, 5.95, 6.75, 8)]],
    "tailypo/shriek": [[a(SNA, 5.15, 6.0, 10), a(B + "Pixie.wav", tone=4, vol=0.7)], [a(FOX, 0.65, 1.15, 9), a(SNA, 6.75, 7.75, 10, 0.7)]],
    "tailypo/chirp": [[a(E1 + "cute_04.ogg", tone=2)], [a(E1 + "cute_05.ogg", tone=1)]],
    "tailypo/howl": [[a(CHASE, 0.3, 2.9, 5, 0.9)], [a(CHASE, 8.1, 11.0, 4, 0.9)]],
    "tailypo/death": [[a(SNA, 1.65, 2.85, 9)]],
    "dwarf/cackle": [[a(E1 + "troll_01.ogg", tone=2), a(E1 + "troll_03.ogg", tone=2, at=0.35), a(E1 + "troll_01.ogg", tone=3, at=0.65)], [a(E1 + "troll_02.ogg", tone=2), a(E1 + "troll_03.ogg", tone=4, at=0.5)], [a(M + "monster-1.wav", tone=2), a(M + "monster-3.wav", tone=3, at=0.45)]],
    "dwarf/growl": [[a(E1 + "troll_02.ogg")], [a(M + "monster-8.wav", tone=1)], [a(E1 + "grunt_05.ogg")]],
    "dwarf/shriek": [[a(E1 + "scream_01.ogg", tone=-3), a(M + "monster-6.wav", tone=1, vol=0.7)], [a(E1 + "scream_02.ogg", tone=-3), a(M + "monster-4.wav", vol=0.7)]],
    "dwarf/death": [[a(E2 + "die_03.ogg", tone=-1), a(M + "monster-10.wav", vol=0.6, at=0.1)]],
    "fairy/shriek": [[a(B + "Dieing pixie.wav", tone=4)]],
    "fairy/death": [[a(B + "Dieing pixie.wav", tone=2)]],
    "grey/shriek": [[a(E1 + "alien_02.ogg", tone=-2), a(E1 + "alien_03.ogg", tone=-3, vol=0.8, at=0.1)], [a(E1 + "alien_01.ogg", tone=-3), a(E1 + "alien_03.ogg", vol=0.8, at=0.15)]],
    "grey/death": [[a(E1 + "alien_03.ogg", tone=-7), a(E1 + "alien_02.ogg", tone=-9, vol=0.8, at=0.3)]],
    "mothman/moth_screech": [[a(B + "Dieing pixie.wav", tone=-5), a(B + "Spirit Shout.wav", tone=-2, vol=0.7), a(ELK2, 1.95, 5.1, 2, 0.5)], [a(B + "Dieing pixie.wav", tone=-7), a(SN3, 9.45, 11.05, 2, 0.6), a(ELK1, 2.8, 4.9, 3, 0.5)]],
    "mothman/hiss": [[a(B + "Beast Growl 1.wav", tone=-2), a(E1 + "monster_02.ogg", tone=-4, vol=0.7)], [a(E2 + "monster_19.ogg", tone=-5), a(B + "Beast Growl 1.wav", tone=-4, vol=0.6)]],
    "mothman/death": [[a(B + "Spirit Shout.wav", tone=-8), a(B + "Dieing Beast.wav", tone=-5, vol=0.7, at=0.3)]],
    "witch/shriek": [[a(B + "Spirit Shout.wav", tone=2), a(SNA, 10.65, 11.85, 5, 0.5)], [a(B + "Spirit Shout.wav", tone=0), a(ELK1, 2.8, 4.9, 4, 0.5)]],
    "witch/growl": [[a(SNA, 1.65, 2.85, 2)], [a(SNA, 0.1, 1.15, 1)]],
    "witch/death": [[a(B + "Spirit Shout.wav", tone=-2), a(B + "Dieing pixie.wav", tone=-3, vol=0.5, at=0.4)]],
    "grafton/breath": [[a(E2 + "snore_02.ogg", tone=-8), a(B + "Beast Growl 4.wav", 0.1, 2.2, -3, 0.5)], [a(E2 + "snore_02.ogg", tone=-10), a(E1 + "burble_01.ogg", tone=-9, vol=0.3, at=0.2)]],
    "grafton/howl": [[a(B + "Demon Growl.wav", 0.3, 4.6, -3), a(WOLF, 0.15, 5.0, -14, 0.5)], [a(B + "Demon Growl.wav", 0.3, 4.6, -5), a(DEEP, 0.3, 4.5, 1, 0.5)]],
    "grafton/growl": [[a(B + "Beast Growl 4.wav", 0.1, 2.0, -2), a(E1 + "burble_02.ogg", tone=-7, vol=0.4)]],
    "grafton/shriek": [[a(B + "Demon Growl.wav", 0.3, 3.2, 1), a(SN1, 9.7, 12.8, -8, 0.5)]],
    "grafton/death": [[a(B + "Demon Growl.wav", 0.3, 4.6, -6), a(B + "Dieing Beast.wav", tone=-8, vol=0.6, at=0.4)]],
    # the Snallygaster's own scream stays as it is: the story needs it to sound like a train's whistle
    "snallygaster/roar": [[a(DEEP, 0.15, 5.0, 3), a(SN3, 2.85, 5.15, -9, 0.6)], [a(DEEP, 0.15, 5.0, 1), a(SN1, 0.15, 3.45, -9, 0.6)]],
    "snallygaster/hiss": [[a(E2 + "monster_19.ogg", tone=-8), a(B + "Beast Growl 1.wav", tone=-6, vol=0.5)]],
    "snallygaster/growl": [[a(B + "Beast Growl 3.wav", tone=-3), a(SN1, 4.95, 8.75, -10, 0.5)]],
    "sheepsquatch/cf2_bellow": [[a(CUBS, 0.35, 2.15, -8), a(SN1, 0.15, 3.45, -4, 0.7), a(DEEP, 0.3, 3.0, 4, 0.35)], [a(CUBS, 3.05, 4.05, -9), a(SN1, 9.7, 12.8, -4, 0.7)]],
    "sheepsquatch/snort": [[a(E1 + "nose.ogg", tone=-5), a(E1 + "nose.ogg", tone=-6, at=0.45)], [("snort", 0.5, 250, 1800, 7), a(E1 + "nose.ogg", tone=-7, vol=0.7)]],
    "sheepsquatch/growl": [[a(SN1, 4.95, 7.0, -4)]],
    "sheepsquatch/death": [[a(CUBS, 0.35, 2.15, -10), a(SN1, 9.7, 12.8, -8, 0.7)]],
    # ---------------- the woods
    "owl": [[a(N + "nri-SpottedOwlYOSE.mp3", 0.4, 4.9)]],
    "nightbird": [[a(N + "nri-CommonPoorwillGRBA.mp3", 1.0, 6.2)]],
    "raven": [[a(N + "yell-RavenBlackSandBasin.mp3", 4.9, 7.9)], [a(N + "yell-RavenBlackSandBasin.mp3", 7.2, 8.9)]],
    "bird": [[a(N + "yell-YELLDawnChorus.mp3", x, y)] for x, y in ((4.0, 6.4), (19.0, 22.4), (28.8, 31.3), (32.4, 35.2), (45.2, 47.8), (49.1, 52.0))],
    "door_open": [[a(D + "qubodup-DoorOpen0%d.ogg" % i)] for i in (1, 5, 7, 8)],
    "door_close": [[a(D + "qubodup-DoorClose%02d.ogg" % i)] for i in (1, 3, 7, 8)],
    "step_grass": [[a(S + "grass_%d.wav" % i)] for i in range(1, 7)],
    "step_wood": [[a(S + "wood_%d.wav" % i)] for i in range(1, 9)],
    "step_stone": [[a(S + "stone_%d.wav" % i)] for i in range(1, 7)],
    "step_gravel": [[a(S + "gravel_%d.wav" % i)] for i in range(1, 9)],
    "step_mud": [[a(S + "mud_%d.wav" % i)] for i in range(1, 7)],
    "thunder": [[a("shared/nri-Thunder.mp3", 3.0, 12.0)], [a("shared/nri-Thunder.mp3", 12.0, 22.0)]],
}
# The loudest moment of some of those again, for blows and wounds (they come fast): who -> (from, seconds)
ATTACK = {"bear": ("roar", 1.0), "coyote": ("growl", 0.5), "bobcat": ("hiss", 0.7), "bigfoot": ("roar", 1.2), "wendigo": ("shriek", 1.0), "dwarf": ("cackle", 0.7),
    "hidebehind": ("growl", 0.9), "tailypo": ("growl", 0.5), "mothman": ("moth_screech", 1.0), "witch": ("shriek", 0.9), "grey": ("shriek", 0.6), "bladenboro": ("hiss", 0.8),
    "chupacabra": ("hiss", 0.8), "sheepsquatch": ("cf2_bellow", 1.1), "snallygaster": ("roar", 1.4)}
PAIN = {"bear": ("shriek", 0.7), "coyote": ("shriek", 0.4), "bobcat": ("growl", 0.5), "bigfoot": ("shriek", 0.8), "wendigo": ("growl", 0.7), "dwarf": ("shriek", 0.45),
    "hidebehind": ("shriek", 0.5), "tailypo": ("shriek", 0.4), "mothman": ("moth_screech", 0.6), "witch": ("shriek", 0.6), "grey": ("shriek", 0.4), "bladenboro": ("growl", 0.6),
    "chupacabra": ("growl", 0.5), "sheepsquatch": ("cf2_bellow", 0.7), "snallygaster": ("roar", 0.8), "grafton": ("growl", 0.8), "deer": ("shriek", 0.4)}
# how loud each is (dB): like the made-up sound it stands in for, so every volume in the game still fits
LOUD = {"roar": -9, "shriek": -9, "attack": -10, "pain": -12, "howl": -11, "growl": -14, "hiss": -14, "death": -10, "moth_screech": -8, "cf2_bellow": -11, "snort": -12,
    "breath": -14, "cackle": -12, "chirp": -10, "step": -23, "door": -21, "thunder": -9, "owl": -11, "nightbird": -13, "raven": -12, "bird": -13,
    "crickets": -16, "frogs": -17, "river": -15, "wind": -15, "rain": -14, "rain_roof": -15}
# (thunder right overhead stays made up: sharper than any free recording of one)
# goes round and round: file, from, to, filter
LOOPS = {
    "crickets": (N + "nri-Cricket.mp3", 5.0, 25.5, "highpass=f=3000:p=2,highpass=f=3000:p=2,lowpass=f=7000"),
    "frogs": (N + "yell-ChorusFrogs.mp3", 1.0, 21.0, "highpass=f=900"),
    "river": (N + "nri-StreamMUWO.mp3", 0.25, 4.75, "highpass=f=90"),
    "wind": ("shared/wind.ogg", 0.0, 20.0, "anull"),
    "rain": ("shared/rain.ogg", 0.0, 4.0, "anull"),
    "rain_roof": ("shared/rain.ogg", 0.0, 4.0, "lowpass=f=1500,bass=g=5:f=220"),
}


def load(f, t0, t1, tone=0.0, af=""):
    r = 2 ** (tone / 12)
    fx = (["atrim=%g:%s" % (t0, t1 or 999)] if t0 or t1 else []) + ["aresample=%d" % RATE] + (["asetrate=%d" % round(RATE * r), "aresample=%d" % RATE] if tone else []) + ([af] if af else [])
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", O + f, "-ac", "1", "-af", ",".join(fx), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(np.float64)
    assert len(x) > 500, (f, t0, t1)
    return x


def loud(x):
    """How loud the loud part is (not the silence round it)."""
    n = RATE // 50
    e = np.sqrt((x[:len(x) // n * n].reshape(-1, n) ** 2).mean(1))
    return np.sqrt((e[e > e.max() * 0.25] ** 2).mean())


def mix(layers):
    parts = []
    for q in layers:
        if q[0] == "snort":
            x, vol, at = snort(*q[1:5]), 1.0, q[5] if len(q) > 5 else 0.0
        else:
            x, vol, at = load(*q[:4]), q[4], q[5]
        k = min(len(x) // 3, int(0.012 * RATE)), min(len(x) // 3, int(0.12 * RATE))
        x[:k[0]] *= np.linspace(0, 1, k[0])
        x[-k[1]:] *= np.linspace(1, 0, k[1]) ** 2
        parts.append((x / max(loud(x), 1e-6) * vol, int(at * RATE)))
    o = np.zeros(max(len(x) + i for x, i in parts))
    for x, i in parts:
        o[i:i + len(x)] += x
    return o


def even(x, db):
    """Steps and doors are over in a moment: the same power in each, so no step sticks out."""
    x = x * 10 ** (db / 20) / np.sqrt((x ** 2).mean())
    return np.clip(x * min(1.0, 0.92 / np.abs(x).max()), -0.95, 0.95)


def level(x, db):
    """To that loudness, turned down for a moment where a peak would go over."""
    for _ in range(3):
        x = x / loud(x) * 10 ** (db / 20)
        n = RATE // 200
        k = -(-len(x) // n)
        top = np.abs(np.pad(x, (0, k * n - len(x)))).reshape(k, n).max(1)
        top = np.pad(top, 3, mode="edge")
        g = np.minimum(1, 0.92 / np.maximum(np.max([top[i:i + k] for i in range(7)], axis=0), 1e-9))
        g = np.convolve(np.pad(g, 2, mode="edge"), np.ones(5) / 5, "valid")
        x = x * np.interp(np.arange(len(x)), np.arange(k) * n + n / 2, g)
    return np.clip(x, -0.95, 0.95)


def burst(x, secs):
    """The loudest `secs` of it."""
    n = int(secs * RATE)
    if len(x) > n:
        c = np.cumsum(np.concatenate([[0], x ** 2]))
        i = int((c[n:] - c[:-n]).argmax())
        x = x[i:i + n].copy()
        x[:600] *= np.linspace(0, 1, 600)
        x[-n // 3:] *= np.linspace(1, 0, len(x[-n // 3:])) ** 1.5
    return x


def how_loud(name):
    key = name.rsplit("_", 1)[0] if name.rsplit("_", 1)[-1].isdigit() else name
    key = key.split("/")[-1]
    return LOUD.get(key, LOUD.get(key.split("_")[0], -14))


def one(job):
    name, kind, q, out = job
    if kind == "loop":
        x = load(q[0], q[1], q[2], 0, q[3])
        f = int((0.8 if q[2] - q[1] > 6 else 0.3) * RATE)
        n = len(x) - f
        k = np.linspace(0, 1, f)
        x[:f] = x[:f] * np.sqrt(k) + x[n:] * np.sqrt(1 - k)
        x = level(x[:n], how_loud(name))
    else:
        x = (even if name.startswith(("step", "door")) else level)(burst(mix(q), kind) if kind else mix(q), how_loud(name))
    sf.write(out, x.astype(np.float32), RATE, format="OGG", subtype="VORBIS", compression_level=0.6)
    return name, out, len(x) / RATE


if __name__ == "__main__":
    tmp = next((v[6:] for v in sys.argv if v.startswith("--wav=")), "") or tempfile.mkdtemp()
    os.makedirs(tmp, exist_ok=True)
    jobs = [("%s_%d" % (n, i + 1), 0, q, "%s/%s_%d.ogg" % (tmp, n.replace("/", "-"), i + 1)) for n, v in SOUNDS.items() for i, q in enumerate(v)]
    for short, what in ((ATTACK, "attack"), (PAIN, "pain")):
        for w, (src, secs) in short.items():
            jobs += [("%s/%s_%d" % (w, what, i + 1), secs, q, "%s/%s-%s_%d.ogg" % (tmp, w, what, i + 1)) for i, q in enumerate(SOUNDS[w + "/" + src])]
    jobs += [(n, "loop", q, "%s/%s.ogg" % (tmp, n)) for n, q in LOOPS.items()]
    with cf.ThreadPoolExecutor(6) as pool:
        done = list(pool.map(one, jobs))
    pack(os.path.join(ROOT, "art", "sounds.bin"), [(n, o) for n, o, _ in done])
