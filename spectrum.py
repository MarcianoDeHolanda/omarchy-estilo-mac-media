#!/usr/bin/python3
"""Read only the local output monitor and emit ten normalized spectrum bands."""

import ctypes as ct
import json
import os
import subprocess
from pathlib import Path

import numpy as np

RATE = 16000
BLOCK = 512
PA_STREAM_RECORD = 2
PA_SAMPLE_S16LE = 3
DEFAULT = 2**32 - 1


class SampleSpec(ct.Structure):
    _fields_ = [("format", ct.c_int), ("rate", ct.c_uint32), ("channels", ct.c_uint8)]


class BufferAttr(ct.Structure):
    _fields_ = [(name, ct.c_uint32) for name in ("maxlength", "tlength", "prebuf", "minreq", "fragsize")]


class Spectrum:
    def __init__(self):
        self.window = np.hanning(BLOCK)
        frequencies = np.fft.rfftfreq(BLOCK, 1 / RATE)
        edges = np.searchsorted(frequencies, np.geomspace(60, 7000, 11))
        self.bands = [slice(lo, max(lo + 1, hi)) for lo, hi in zip(edges, edges[1:])]
        self.levels = np.zeros(len(self.bands))

    def measure(self, samples):
        samples = np.frombuffer(samples, dtype="<i2") / 32768
        bins = np.abs(np.fft.rfft((samples - samples.mean()) * self.window)) * (2 / self.window.sum())
        peaks = np.array([bins[band].max() for band in self.bands])
        decibels = 20 * np.log10(np.maximum(peaks, 1e-8))
        levels = np.clip((decibels + 60) / 50, 0, 1)
        self.levels = np.where(levels > self.levels, levels, self.levels * 0.74 + levels * 0.26)
        return [round(float(level), 3) for level in self.levels]


def run():
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
    server = f"unix:{runtime}/pulse/native"
    sink = subprocess.check_output(
        ["/usr/bin/pactl", f"--server={server}", "get-default-sink"], timeout=2
    ).strip()
    if not sink:
        raise RuntimeError("No local audio output found")

    pulse = ct.CDLL("libpulse-simple.so.0")
    pulse.pa_simple_new.argtypes = [
        ct.c_char_p, ct.c_char_p, ct.c_int, ct.c_char_p, ct.c_char_p,
        ct.POINTER(SampleSpec), ct.c_void_p, ct.POINTER(BufferAttr), ct.POINTER(ct.c_int),
    ]
    pulse.pa_simple_new.restype = ct.c_void_p
    pulse.pa_simple_read.argtypes = [ct.c_void_p, ct.c_void_p, ct.c_size_t, ct.POINTER(ct.c_int)]
    pulse.pa_simple_read.restype = ct.c_int
    pulse.pa_simple_free.argtypes = [ct.c_void_p]
    pulse.pa_simple_free.restype = None

    spec = SampleSpec(PA_SAMPLE_S16LE, RATE, 1)
    attr = BufferAttr(DEFAULT, DEFAULT, DEFAULT, DEFAULT, BLOCK * 2)
    error = ct.c_int()
    stream = pulse.pa_simple_new(
        os.fsencode(server), b"Estilo Mac", PA_STREAM_RECORD, sink + b".monitor",
        b"Media spectrum", ct.byref(spec), None, ct.byref(attr), ct.byref(error),
    )
    if not stream:
        raise RuntimeError(f"Output monitor unavailable ({error.value})")

    signal = Spectrum()
    buffer = ct.create_string_buffer(BLOCK * 2)
    try:
        while pulse.pa_simple_read(stream, buffer, len(buffer), ct.byref(error)) == 0:
            print(json.dumps(signal.measure(buffer)), flush=True)
    finally:
        pulse.pa_simple_free(stream)


if __name__ == "__main__":
    try:
        run()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error))
