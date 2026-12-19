#!/usr/bin/env python3
"""Build the game's audio pack from the recordings data/audio/pack.json names.

The pack is the sound the game plays instead of the sounds it synthesises: seven district
beds, a crowd, traffic, five shopfronts, the trains, three engines, a horn each, and the
interface's eleven events. Every file is a CC0 recording from freesound.org; the licence, the
page it came from and what was done to it are recorded in data/audio/pack.json beside the
file, so the provenance of a sound can be audited without asking anyone.

What it does to a recording, and why:

  * a loop (bed, engine, roll, station) is cut from the steadiest stretch of the source, so a
    bed does not have a car door slam in the middle of it every time it repeats;
  * the cut is crossfaded into itself, so the loop's seam is not a click;
  * a one-shot (a click, a horn, a chime) is cut from its loudest transient to where it has
    fallen away, so a file called accept.wav is the sound of accepting and not three seconds
    of a room;
  * every file is brought to one level, so the trims in AudioDirector are the mix and a new
    recording does not arrive 12 dB louder than the one it replaces.

Requires ffmpeg, numpy and scipy. Run from the repository root:

    python3 tools/audio_pack.py            # build every file the pack names
    python3 tools/audio_pack.py --measure  # measure what is in the tree, write nothing else
    python3 tools/audio_pack.py --only gate,ticket  # build named slots and touch nothing else
"""

import argparse
import hashlib
import json
import os
import subprocess
import sys

import numpy as np
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACK_JSON = os.path.join(ROOT, "data", "audio", "pack.json")
CACHE = os.environ.get("MASHWAR_AUDIO_CACHE", "/tmp/mashwar-audio-src")

# Where each file goes and what it is for. The names the loaders ask for, not a scheme of my
# own: bed_<district>.ogg and friends are the contract in data/audio/pack.json, and the rest are
# the paths data/audio/{ui,radio,vehicles,metro}.json name.
SLOTS = [
    # slot, directory, file, kind, seconds, rate, format, prefer_start_s
    ("bed_downtown", "ambience", "bed_downtown.ogg", "loop", 24.0, 22050, "ogg", 0.0),
    ("bed_nasr_city", "ambience", "bed_nasr_city.ogg", "loop", 24.0, 22050, "ogg", 0.0),
    ("bed_heliopolis", "ambience", "bed_heliopolis.ogg", "loop", 24.0, 22050, "ogg", 0.0),
    ("bed_ain_shams", "ambience", "bed_ain_shams.ogg", "loop", 24.0, 22050, "ogg", 0.0),
    ("bed_matariya", "ambience", "bed_matariya.ogg", "loop", 24.0, 22050, "ogg", 0.0),
    ("bed_shubra", "ambience", "bed_shubra.ogg", "loop", 24.0, 22050, "ogg", 0.0),
    ("bed_el_marg", "ambience", "bed_el_marg.ogg", "loop", 24.0, 22050, "ogg", 0.0),
    ("crowd", "ambience", "crowd.ogg", "loop", 12.0, 22050, "ogg", 0.0),
    ("traffic", "ambience", "traffic.ogg", "loop", 16.0, 22050, "ogg", 0.0),
    ("shop_food", "ambience", "shop_food.ogg", "loop", 10.0, 22050, "ogg", 0.0),
    ("shop_talk", "ambience", "shop_talk.ogg", "loop", 12.0, 22050, "ogg", 0.0),
    ("shop_retail", "ambience", "shop_retail.ogg", "loop", 12.0, 22050, "ogg", 210.0),
    ("shop_quiet", "ambience", "shop_quiet.ogg", "loop", 10.0, 22050, "ogg", 0.0),
    ("shop_service", "ambience", "shop_service.ogg", "loop", 10.0, 22050, "ogg", 0.0),
    ("roll", "metro", "roll.ogg", "loop", 12.0, 22050, "ogg", 0.0),
    ("doors", "metro", "doors.wav", "oneshot", 3.0, 22050, "wav", 0.0),
    ("chime", "metro", "chime.wav", "oneshot", 2.6, 22050, "wav", 0.0),
    ("platform", "metro", "platform.ogg", "loop", 15.0, 22050, "ogg", 0.0),
    ("motorcycle_engine", "vehicles", "motorcycle_engine.ogg", "loop", 6.0, 22050, "ogg", 0.0),
    ("tuk_tuk_engine", "vehicles", "tuk_tuk_engine.ogg", "loop", 6.0, 22050, "ogg", 18.0),
    ("microbus_engine", "vehicles", "microbus_engine.ogg", "loop", 6.0, 22050, "ogg", 0.0),
    ("tyre", "vehicles", "tyre.ogg", "loop", 6.0, 22050, "ogg", 0.0),
    ("skid", "vehicles", "skid.ogg", "loop", 2.5, 22050, "ogg", 0.0),
    ("horn_motorcycle", "vehicles", "horn_motorcycle.wav", "oneshot", 2.0, 22050, "wav", 0.0),
    ("horn_tuk_tuk", "vehicles", "horn_tuk_tuk.wav", "oneshot", 2.0, 22050, "wav", 0.0),
    ("horn_microbus", "vehicles", "horn_microbus.wav", "oneshot", 2.5, 22050, "wav", 0.0),
    ("job_offer", "ui", "job_offer.wav", "oneshot", 1.6, 22050, "wav", 0.0),
    ("accept", "ui", "accept.wav", "oneshot", 0.4, 22050, "wav", 0.0),
    ("pickup", "ui", "pickup.wav", "oneshot", 0.3, 22050, "wav", 0.0),
    ("delivery", "ui", "delivery.wav", "oneshot", 0.3, 22050, "wav", 0.0),
    ("payout", "ui", "payout.wav", "oneshot", 0.5, 22050, "wav", 0.0),
    ("error", "ui", "error.wav", "oneshot", 0.6, 22050, "wav", 0.0),
    ("menu_open", "ui", "menu_open.wav", "oneshot", 0.4, 22050, "wav", 0.0),
    ("menu_close", "ui", "menu_close.wav", "oneshot", 0.8, 22050, "wav", 0.0),
    ("toggle", "ui", "toggle.wav", "oneshot", 0.25, 22050, "wav", 0.0),
    ("notice", "ui", "notice.wav", "oneshot", 1.2, 22050, "wav", 0.0),
    ("purchase", "ui", "purchase.wav", "oneshot", 1.6, 22050, "wav", 0.0),
    # 7.7: the sounds the gate names that the pack did not carry - the player on foot, the
    # vehicle's door, the hit, the load in the back, and the two things a station does to a
    # player's ticket. Every one is a one-shot: an action, not a state.
    ("footstep_1", "player", "footstep_1.wav", "oneshot", 0.8, 22050, "wav", 0.0),
    ("footstep_2", "player", "footstep_2.wav", "oneshot", 0.8, 22050, "wav", 0.0),
    ("footstep_3", "player", "footstep_3.wav", "oneshot", 0.8, 22050, "wav", 0.0),
    ("door_car", "vehicles", "door_car.wav", "oneshot", 1.2, 22050, "wav", 0.0),
    ("impact", "vehicles", "impact.wav", "oneshot", 1.6, 22050, "wav", 0.0),
    ("cargo", "vehicles", "cargo.wav", "oneshot", 1.2, 22050, "wav", 0.0),
    ("call", "ambience", "call.ogg", "whole", 64.2, 22050, "ogg", 0.0),
    ("gate", "metro", "gate.wav", "oneshot", 1.0, 22050, "wav", 0.0),
    ("ticket", "metro", "ticket.wav", "oneshot", 1.8, 22050, "wav", 0.0),
    ("cairo_one", "radio", "cairo_one.ogg", "loop", 14.0, 44100, "ogg", 0.0),
    ("shaabi", "radio", "shaabi.ogg", "loop", 15.0, 44100, "ogg", 0.0),
]

# The level each kind of file is brought to. A bed is matched by A-weighted loudness rather than
# plain RMS: a hiss and a market can sit at the same RMS and be 8 dB apart to an ear, and a mix
# where one district's bed is twice as loud as the next has to be fixed by hand in the table. The
# plain RMS is measured too, so the difference between the two is on the record. A one-shot is an
# event, so its peak is what matters.
LOOP_LOUDNESS_DBFS = -26.0
ONESHOT_PEAK_DBFS = -6.0
# Vorbis overshoots the samples it was given by up to half a dB, so the guard sits under the
# limiter's -1 dBFS ceiling with room for that: nothing in the pack leaves the decoder over -1.
PEAK_GUARD_DBFS = -2.0
FADE_SECONDS = 0.4
HIGHPASS_HZ = 25.0


def db(x: float) -> float:
    return 20.0 * np.log10(max(float(x), 1e-9))


def sha256_of(path: str) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def decode(path: str, rate: int) -> np.ndarray:
    result = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "1", "-ar", str(rate), "-"],
        capture_output=True, check=True)
    return np.frombuffer(result.stdout, dtype="<f4").astype(np.float64)


def encode(samples: np.ndarray, rate: int, out_path: str, fmt: str) -> None:
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    raw = samples.astype("<f4").tobytes()
    if fmt == "ogg":
        quality = "5" if rate >= 44100 else "3"
        cmd = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(rate), "-ac", "1", "-i", "-",
               "-c:a", "libvorbis", "-q:a", quality, out_path]
    else:
        # 16-bit PCM, not IMA ADPCM: Godot 4.7.2 refuses an IMA
        # ADPCM WAV both at import and when one is read off disk ("not PCM"), and a pack that
        # only works once the editor has been opened is not a pack.
        cmd = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(rate), "-ac", "1", "-i", "-",
               "-c:a", "pcm_s16le", out_path]
    subprocess.run(cmd, input=raw, capture_output=True, check=True)


def rms_envelope(samples: np.ndarray, rate: int, hop: float = 0.1) -> np.ndarray:
    size = max(int(rate * hop), 1)
    count = max(len(samples) // size, 1)
    frames = samples[: count * size].reshape(count, size)
    return np.sqrt(np.mean(frames ** 2, axis=1))


def steadiest_start(samples: np.ndarray, rate: int, seconds: float, prefer: float) -> float:
    """The start of the stretch that holds still longest: what a loop should repeat."""
    window = max(int(seconds / 0.1), 1)
    env = rms_envelope(samples, rate)
    if len(env) <= window:
        return 0.0
    best = None
    for start in range(0, len(env) - window):
        chunk = env[start:start + window]
        level = float(np.mean(chunk))
        if level < 1e-4:
            continue
        score = float(np.std(chunk) / level)
        # A stretch the operator asked for wins unless it is much less steady.
        score += 0.05 * abs(start * 0.1 - prefer) / max(seconds, 1.0)
        if best is None or score < best[0]:
            best = (score, start)
    if best is None:
        return 0.0
    return best[1] * 0.1


def cut_loop(samples: np.ndarray, rate: int, seconds: float, prefer: float) -> tuple:
    start = steadiest_start(samples, rate, seconds, prefer)
    fade = int(FADE_SECONDS * rate)
    begin = int(start * rate)
    end = begin + int(seconds * rate) + fade
    if end > len(samples):
        end = len(samples)
        begin = max(0, end - int(seconds * rate) - fade)
    chunk = samples[begin:end].copy()
    if len(chunk) < int(seconds * rate):
        chunk = np.pad(chunk, (0, int(seconds * rate) - len(chunk)))
    if fade > 0 and len(chunk) > 2 * fade:
        head = chunk[:fade].copy()
        tail = chunk[-fade:].copy()
        ramp = np.linspace(0.0, 1.0, fade) ** 0.5
        chunk[:fade] = head * ramp + tail * (1.0 - ramp) ** 0.5
        chunk = chunk[: len(chunk) - fade]
    return chunk, begin / float(rate)


def cut_oneshot(samples: np.ndarray, rate: int, max_seconds: float) -> tuple:
    if len(samples) == 0:
        return samples, 0.0
    peak_at = int(np.argmax(np.abs(samples)))
    start = max(0, peak_at - int(0.06 * rate))
    limit = min(len(samples), start + int(max_seconds * rate))
    # The end: where the tail has fallen away, measured over a short window so a zero crossing
    # in a decaying sine does not end the file early.
    env = rms_envelope(samples, rate, hop=0.02)
    hop = max(int(0.02 * rate), 1)
    floor = float(np.max(env)) * 0.002
    end = limit
    for index in range(peak_at // hop, len(env)):
        if env[index] < floor:
            end = min(limit, index * hop + hop)
            break
    end = max(end, min(limit, start + int(0.05 * rate)))
    chunk = samples[start:end].copy()
    fade_in = min(int(0.004 * rate), len(chunk) // 4)
    fade_out = min(int(0.05 * rate), len(chunk) // 2)
    if fade_in > 0:
        chunk[:fade_in] *= np.linspace(0.0, 1.0, fade_in)
    if fade_out > 0:
        chunk[-fade_out:] *= np.linspace(1.0, 0.0, fade_out)
    return chunk, start / float(rate)


def a_weight_db(freqs: np.ndarray) -> np.ndarray:
    """IEC 61672 A-weighting, in dB, for a set of frequencies in Hz."""
    f2 = np.maximum(freqs, 1e-6) ** 2
    numerator = (12194.0 ** 2) * (f2 ** 2)
    denominator = ((f2 + 20.6 ** 2)
                   * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2))
                   * (f2 + 12194.0 ** 2))
    return 20.0 * np.log10(np.maximum(numerator / denominator, 1e-30)) - 2.0


def a_weighted_rms(chunk: np.ndarray, rate: int) -> float:
    """Loudness the way an ear hears it: the same mean square, weighted by A."""
    if len(chunk) < 64:
        return -120.0
    spectrum = np.abs(np.fft.rfft(chunk)) ** 2
    freqs = np.fft.rfftfreq(len(chunk), 1.0 / rate)
    weight = 10.0 ** (a_weight_db(freqs) / 10.0)
    power = np.sum(spectrum * weight) / (len(chunk) ** 2)
    # One-sided spectrum: every bin but DC and Nyquist stands for its negative twin.
    power *= 2.0
    return db(np.sqrt(max(power, 1e-30)))


def soft_clip(chunk: np.ndarray, guard: float) -> np.ndarray:
    """Hold the loudest transients under the guard without touching the body of the sound.

    A plain scale-down would fix the peak by making the whole bed quiet: one slammed door in a
    street recording would set the level for the twenty-four seconds around it.
    """
    peak = float(np.max(np.abs(chunk))) if len(chunk) else 0.0
    if peak <= guard:
        return chunk
    knee = guard * 0.6
    span = guard - knee
    magnitude = np.abs(chunk)
    over = magnitude > knee
    out = chunk.copy()
    out[over] = np.sign(chunk[over]) * (knee + span * np.tanh((magnitude[over] - knee) / span))
    return out


def level_for(chunk: np.ndarray, kind: str, rate: int) -> tuple:
    guard = 10.0 ** (PEAK_GUARD_DBFS / 20.0)
    if kind == "loop":
        loudness = a_weighted_rms(chunk, rate)
        gain = 10.0 ** (LOOP_LOUDNESS_DBFS / 20.0) / max(10.0 ** (loudness / 20.0), 1e-9)
        scaled = soft_clip(chunk * gain, guard)
    else:
        peak = float(np.max(np.abs(chunk)))
        gain = 10.0 ** (ONESHOT_PEAK_DBFS / 20.0) / max(peak, 1e-9)
        scaled = soft_clip(chunk * gain, guard)
    return scaled, gain


def highpass(chunk: np.ndarray, rate: int) -> np.ndarray:
    if len(chunk) < 64:
        return chunk
    sos = signal.butter(2, HIGHPASS_HZ / (rate / 2.0), btype="highpass", output="sos")
    return signal.sosfilt(sos, chunk)


def centroid_hz(chunk: np.ndarray, rate: int) -> float:
    if len(chunk) < 1024:
        return 0.0
    window = np.hanning(len(chunk))
    spectrum = np.abs(np.fft.rfft(chunk * window))
    freqs = np.fft.rfftfreq(len(chunk), 1.0 / rate)
    total = float(np.sum(spectrum))
    return float(np.sum(freqs * spectrum) / total) if total > 0 else 0.0


def measure(path: str, rate: int) -> dict:
    samples = decode(path, rate)
    peak = float(np.max(np.abs(samples))) if len(samples) else 0.0
    rms = float(np.sqrt(np.mean(samples ** 2))) if len(samples) else 0.0
    # A loop's seam: the twenty milliseconds that straddle the wrap, against the body of the
    # file. A click is a seam far louder or far quieter than the sound either side of it, not a
    # large sample-to-sample step, which a hiss has everywhere.
    edge = max(int(0.01 * rate), 1)
    seam_rms = float(np.sqrt(np.mean(np.concatenate([samples[-edge:], samples[:edge]]) ** 2))) if len(samples) > 2 * edge else rms
    return {
        "duration_s": round(len(samples) / float(rate), 3),
        "peak_dbfs": round(db(peak), 2),
        "rms_dbfs": round(db(rms), 2),
        "a_weighted_rms_dbfs": round(a_weighted_rms(samples, rate), 2),
        "centroid_hz": round(centroid_hz(samples, rate), 1),
        "seam_rms_dbfs": round(db(seam_rms), 2),
        "seam_vs_body_db": round(db(seam_rms) - db(rms), 2),
        "bytes": os.path.getsize(path),
        "sha256": sha256_of(path),
    }


def source_path(entry: dict) -> str:
    os.makedirs(CACHE, exist_ok=True)
    url = entry["source"]["preview"]
    name = os.path.basename(url.split("?")[0])
    path = os.path.join(CACHE, name)
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        subprocess.run(["curl", "-sS", "-L", "--max-time", "180", "-H", "User-Agent: mashwar-audio/1.0",
                        "-o", path, url], check=True)
    return path


def build(measure_only: bool, only: list = None) -> int:
    pack = json.load(open(PACK_JSON))
    by_slot = {entry["slot"]: entry for entry in pack["files"]}
    failures = 0
    for slot, directory, name, kind, seconds, rate, fmt, prefer in SLOTS:
        if only and slot not in only:
            continue
        entry = by_slot.get(slot)
        if entry is None:
            print("missing slot in pack.json: %s" % slot, file=sys.stderr)
            failures += 1
            continue
        out_path = os.path.join(ROOT, "assets", "audio", directory, name)
        if not measure_only:
            source = source_path(entry)
            samples = decode(source, rate)
            samples = highpass(samples, rate)
            if kind == "loop":
                chunk, start_s = cut_loop(samples, rate, seconds, prefer)
            elif kind == "whole":
                # A recording that is the sound in its entirety: the adhan is one call from the
                # first takbir to the last, and cutting it from its loudest transient would start
                # it in the middle. Highpass and level only.
                chunk, start_s = samples, 0.0
            else:
                chunk, start_s = cut_oneshot(samples, rate, seconds)
            scaled, gain = level_for(chunk, kind, rate)
            encode(scaled, rate, out_path, fmt)
            # Vorbis overshoots what it was given: decode what was written and, if it left the
            # decoder above the guard, bring the source down by the overshoot and write it again.
            for _ in range(4):
                written = float(np.max(np.abs(decode(out_path, rate))))
                over = db(written) - (-1.5)
                if over <= 0.0:
                    break
                scaled = scaled * 10.0 ** (-(over + 0.3) / 20.0)
                gain *= 10.0 ** (-(over + 0.3) / 20.0)
                encode(scaled, rate, out_path, fmt)
            entry["processing"] = {
                "cut": ("steadiest %0.1f s" % seconds) if kind == "loop" else ("the whole recording" if kind == "whole" else "loudest transient, %0.1f s cap" % seconds),
                "source_start_s": round(start_s, 2),
                "crossfade_s": FADE_SECONDS if kind == "loop" else 0.0,
                "highpass_hz": HIGHPASS_HZ,
                "target": ("A-weighted %0.1f dBFS" % LOOP_LOUDNESS_DBFS) if kind == "loop" else ("peak %0.1f dBFS" % ONESHOT_PEAK_DBFS),
                "gain_db": round(db(gain), 2),
                "encoder": "ogg vorbis q%s" % ("5" if rate >= 44100 else "3") if fmt == "ogg" else "wav pcm_s16le",
            }
        if not os.path.exists(out_path):
            print("not built: %s" % out_path, file=sys.stderr)
            failures += 1
            continue
        entry["measured"] = measure(out_path, rate)
        m = entry["measured"]
        print("%-20s %-44s %6.2fs peak %6.2f rms %6.2f A %6.2f centroid %7.1f Hz seam %+5.1f dB"
              % (slot, entry["path"].replace("res://", ""), m["duration_s"], m["peak_dbfs"],
                 m["rms_dbfs"], m["a_weighted_rms_dbfs"], m["centroid_hz"], m["seam_vs_body_db"]))
    if not measure_only:
        pack["built_at"] = __import__("datetime").datetime.now().astimezone().isoformat(timespec="seconds")
        with open(PACK_JSON, "w") as handle:
            json.dump(pack, handle, indent=2, ensure_ascii=False)
            handle.write("\n")
    return failures


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--measure", action="store_true", help="measure the files in the tree and write nothing")
    parser.add_argument("--only", default="", help="build only these slots, comma separated, and leave the rest of the tree alone")
    args = parser.parse_args()
    only = [slot.strip() for slot in args.only.split(",") if slot.strip()]
    failures = build(args.measure, only)
    if failures:
        print("%d files are missing or unnamed" % failures, file=sys.stderr)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
