#!/usr/bin/env python3
"""
audio-spectrum.py - Real-time PipeWire audio spectrum analyzer for QuickShell.

Captures default monitor audio via PulseAudio emulation in PipeWire using GStreamer.
Emits about 60 lines a second: the raw strength of the bass (30-150 Hz), the mids
(150-2000 Hz) and the snare's crack (1800-5000 Hz) — the root of the mean power in each,
unscaled, for the reader to scale. A line the same as the one before is left out, so silence
costs nothing.
"""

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

RATE = 48000
FINE = 512                 # 48000 / 2 / 512: about 47 Hz each
THRESHOLD = -55.0          # dB floor (silence below this)
INTERVAL_NS = 16_666_667   # 60 FPS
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
