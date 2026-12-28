#!/usr/bin/env python3
"""Watches the box while a stress test runs: processor per core, temperature, memory of the sclang processes, and audio dropouts.
Also counts the SEQTRAK's MIDI on its own, with aseqdump, so that a loss can be blamed on the right one.
Run: watch.py OUT.tsv SECONDS     Learn: /proc/stat gives ticks since boot, so load is the difference between two readings.
Exit 9 = it was too hot or too full, and the test was stopped (only the process whose number is in STOP)."""
import glob, os, signal, subprocess, sys, threading, time
out, seconds = open(sys.argv[1], "w"), float(sys.argv[2])
seen = dict(clock=0, sysex=0, note=0, control=0, start=0); stamps = []
def witness():
    p = subprocess.Popen(["stdbuf", "-oL", "aseqdump", "-p", "SEQTRAK"], stdout=subprocess.PIPE, text=True)
    globals()["dump"] = p
    for line in p.stdout:
        k = "clock" if "Clock" in line else "sysex" if "System exclusive" in line else "note" if "Note on" in line else "control" if "Control" in line else "start" if "Start" in line else None
        if k: seen[k] += 1
        if k == "clock": stamps.append(time.monotonic())
threading.Thread(target=witness, daemon=True).start()
def cpu():
    return [(sum(map(int, l.split()[1:9])), int(l.split()[4]) + int(l.split()[5])) for l in open("/proc/stat") if l.startswith("cpu")]
def procs():
    r = {}
    for p in glob.glob("/proc/[0-9]*"):
        try:
            name = open(p + "/comm").read().strip()
            if name in ("sclang", "scsynth", "pipewire", "pixilang"):
                f = open(p + "/stat").read().rsplit(")", 1)[1].split()
                r[int(p[6:])] = (name, int(f[11]) + int(f[12]), int(f[21]) * 4 // 1024)
        except OSError: pass
    return r
print("s", "cpu0", "cpu1", "cpu2", "cpu3", "temp", "free_mb", "clock", "clockjit95", "sysex", "notes", "cc", "processes", sep="\t", file=out)
a, b, t0, code, last = cpu(), procs(), time.monotonic(), 0, dict(seen)
while time.monotonic() - t0 < seconds:
    time.sleep(1); c, d = cpu(), procs()
    load = [round(100 - 100 * (y[1] - x[1]) / max(1, y[0] - x[0])) for x, y in zip(a, c)][1:]
    temp = int(open("/sys/class/thermal/thermal_zone0/temp").read()) / 1000
    free = [int(l.split()[1]) // 1024 for l in open("/proc/meminfo") if l.startswith("MemAvail")][0]
    s, stamps[:] = stamps[:], []; g = [y - x for x, y in zip(s, s[1:])]; m = sum(g) / len(g) if g else 0
    jit = sorted(abs(x - m) for x in g)[int(len(g) * .95)] * 1000 if len(g) > 3 else 0
    print(round(time.monotonic() - t0), *load, temp, free, seen["clock"] - last["clock"], round(jit, 2), *(seen[k] - last[k] for k in ("sysex", "note", "control")),
        " ".join(f"{v[0]}:{v[1] - b.get(k, v)[1]}%:{v[2]}MB" for k, v in sorted(d.items())), sep="\t", file=out, flush=True)
    a, b, last = c, d, dict(seen)
    if temp >= 80 or free < 250 or any(v[0] == "sclang" and v[2] > 500 for v in d.values()):
        subprocess.run(["pkill", "-u", str(os.getuid()), "-f", "sg-stress/mother/stress"]); code = 9; print("STOPPED", temp, free, file=out); break
print("total", *(f"{k}={v}" for k, v in seen.items()), sep="\t", file=out); out.close(); dump.terminate(); sys.exit(code)
