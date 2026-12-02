#!/usr/bin/env python3
"""
audio-spectrum.py - Real-time PipeWire audio spectrum analyzer for QuickShell.

Captures default monitor audio via PulseAudio emulation in PipeWire using GStreamer.
Emits normalized 4-band frequency magnitudes [0.00 - 1.00] on stdout at up to ~25 FPS;
a line the same as the one before is left out, so silence costs nothing.
"""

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
THRESHOLD = -55.0  # dB floor (silence below this)
CEIL = -10.0       # dB ceiling (peak magnitude)
INTERVAL_NS = 40_000_000  # 40ms = 25 FPS

def main():
    Gst.init(None)

    # Build GStreamer spectrum pipeline capturing default monitor sink
    pipeline_str = (
        f"pulsesrc device=@DEFAULT_MONITOR@ ! "
        f"audioconvert ! audioresample ! "
        f"spectrum bands={NUM_BANDS} threshold={int(THRESHOLD)} interval={INTERVAL_NS} ! "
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
                    for i in range(NUM_BANDS):
                        db = mag.get_nth(i)
                        norm = max(0.0, min(1.0, (db - THRESHOLD) / (CEIL - THRESHOLD)))
                        vals.append(f"{norm:.2f}")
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
