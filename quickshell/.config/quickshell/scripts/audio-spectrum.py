#!/usr/bin/env python3
"""
audio-spectrum.py - Real-time PipeWire audio spectrum analyzer for QuickShell.

Captures default monitor audio via PulseAudio emulation in PipeWire using GStreamer.
Emits about 60 lines a second: first 4 levels [0.00 - 1.00], bass, low mids, mids and highs;
then the raw loudness of 6 bars from bass to treble, cava's way (bands spaced evenly to the ear,
the plain sum of the sound in each, for the reader to scale); then the raw strength of the bass
(30-150 Hz), the mids (150-2000 Hz) and the snare's crack (1800-5000 Hz): the root of the mean
power in each, unscaled, for the reader to scale. A line the same as the one before is left out, so silence costs nothing.

The bands are the ones we hear, not equal slices: GStreamer's spectrum divides 0 to half the
sample rate evenly, so four of its bands would be 0-6 kHz (nearly all music) and three of hiss.
It is asked for fine bands instead, grouped into bass, low mids, mids and highs.
"""

import itertools
import math
import signal
import sys
import warnings

# Suppress GObject ValueArray deprecation notices
warnings.filterwarnings("ignore", category=DeprecationWarning)

try:
    import gi
    gi.require_version("Gst", "1.0")
    from gi.repository import Gst, GLib
except ImportError as e:
    sys.stderr.write(f"Audio visualizer error: {e}\n")
    sys.exit(1)

NUM_BANDS = 4
RATE = 48000
FINE = 512                 # 48000 / 2 / 512: about 47 Hz each
GROUPS = [(30, 150), (150, 600), (600, 2500), (2500, 10000)]   # bass, low mids, mids, highs (Hz)
TILT = [0, 3, 10, 16]      # dB less headroom for each: music is quieter the higher it goes
THRESHOLD = -55.0  # dB floor (silence below this)
CEIL = -10.0       # dB ceiling (peak magnitude)
INTERVAL_NS = 16_666_667  # 60 FPS
BAR_EDGES = [50 * (10000 / 50) ** (i / 6) for i in range(7)]   # Hz: 50, 121, 292, 707, 1710, 4136, 10000
FPS = 60
PULSE_BANDS = [(30, 150), (150, 2000), (1800, 5000)]   # Hz: bass, mids and a snare's crack, for the island's line



def main():
    Gst.init(None)

    # Build GStreamer spectrum pipeline capturing default monitor sink
    pipeline_str = (
        f"pulsesrc device=@DEFAULT_MONITOR@ ! "
        f"audioconvert ! audioresample ! audio/x-raw,rate={RATE},channels=1 ! "
        f"spectrum bands={FINE} threshold={int(THRESHOLD)} interval={INTERVAL_NS} ! "
        f"fakesink"
    )

    try:
        pipeline = Gst.parse_launch(pipeline_str)
    except Exception as e:
        sys.stderr.write(f"Failed to launch audio pipeline: {e}\n")
        sys.exit(1)

    bus = pipeline.get_bus()
    bus.add_signal_watch()
    loop = GLib.MainLoop()
    last = None

    def on_message(bus, msg):
        nonlocal last
        if msg.type == Gst.MessageType.ELEMENT:
            s = msg.get_structure()
            if s and s.get_name() == "spectrum":
                success, mag = s.get_list("magnitude")
                if success and mag:
                    vals = []
                    width = RATE / 2 / FINE
                    for (low, high), tilt in zip(GROUPS, TILT, strict=True):
                        first, last_i = int(low / width), min(FINE - 1, int(high / width))
                        # the group's loudness: the mean of its powers, back in dB
                        power = sum(10 ** (mag.get_nth(i) / 10) for i in range(first, last_i + 1)) / (last_i - first + 1)
                        db = 10 * math.log10(power) if power > 0 else THRESHOLD
                        # silence stays at 0; the higher ones reach 1 sooner (their ceiling is lower)
                        norm = max(0.0, min(1.0, (db - THRESHOLD) / (CEIL - tilt - THRESHOLD)))
                        vals.append(f"{norm:.2f}")
                    for low, high in itertools.pairwise(BAR_EDGES):
                        first, last_i = int(low / width), max(int(low / width), min(FINE - 1, int(high / width)))
                        amp = sum(10 ** (mag.get_nth(i) / 20) for i in range(first, last_i + 1) if mag.get_nth(i) > THRESHOLD)
                        vals.append(f"{amp:.3f}")
                    # the bass's, the mids' and the snare band's strength, unscaled (bins under the floor count as silence)
                    for low, high in PULSE_BANDS:
                        first, last_i = int(low / width), min(FINE - 1, int(high / width))
                        power = sum(10 ** (mag.get_nth(i) / 10) for i in range(first, last_i + 1)
                                    if mag.get_nth(i) > THRESHOLD) / (last_i - first + 1)
                        vals.append(f"{math.sqrt(power):.5f}")
                    line = " ".join(vals)
                    if line != last:
                        print(line, flush=True)
                        last = line
        elif msg.type == Gst.MessageType.ERROR:
            err, debug = msg.parse_error()
            sys.stderr.write(f"Audio pipeline error: {err} ({debug})\n")
            loop.quit()

    bus.connect("message", on_message)

    def cleanup(signum=None, frame=None):
        loop.quit()

    signal.signal(signal.SIGINT, cleanup)
    signal.signal(signal.SIGTERM, cleanup)

    pipeline.set_state(Gst.State.PLAYING)
    try:
        loop.run()
    finally:
        pipeline.set_state(Gst.State.NULL)

if __name__ == "__main__":
    main()
