"""Render selected signals of a VCD file to PNG waveform images (no GTKWave needed).

Usage: python sim/plot_waves.py sim/tb_spi_master.vcd sim/waves
"""
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt


def parse_vcd(path):
    ids, scope, changes, t = {}, [], {}, 0
    with open(path) as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            if line.startswith("$scope"):
                scope.append(line.split()[2])
            elif line.startswith("$upscope"):
                scope.pop()
            elif line.startswith("$var"):
                p = line.split()
                name = ".".join(scope + [p[4]])
                ids.setdefault(p[3], []).append((name, int(p[2])))
            elif line[0] == "#":
                t = int(line[1:])
            elif line[0] in "01xzXZ" and len(line) > 1 and line[1:] in ids:
                for name, _ in ids[line[1:]]:
                    changes.setdefault(name, []).append((t, line[0]))
            elif line[0] in "bB":
                val, code = line[1:].split()
                for name, _ in ids.get(code, []):
                    changes.setdefault(name, []).append((t, val))
    return changes


def value_at(ch, t):
    v = "x"
    for tt, vv in ch:
        if tt > t:
            break
        v = vv
    return v


def plot(changes, signals, t0, t1, title, out, unit=1000):
    fig, axes = plt.subplots(len(signals), 1, figsize=(14, 0.75 * len(signals) + 1), sharex=True)
    for ax, (label, name, kind) in zip(axes, signals):
        ch = changes[name]
        pts = [(t0, value_at(ch, t0))] + [(t, v) for t, v in ch if t0 < t < t1] + [(t1, None)]
        for (ta, va), (tb, _) in zip(pts, pts[1:]):
            xa, xb = ta / unit, tb / unit
            if kind == "bit":
                y = {"1": 1, "0": 0}.get(va, 0.5)
                color = "tab:blue" if va in "01" else "tab:red"
                ax.plot([xa, xb], [y, y], color=color, lw=1.5)
                ax.axvline(xa, ymin=0.1, ymax=0.9, color="tab:blue", lw=0.6, alpha=0.6)
            else:
                ax.fill_between([xa, xb], 0.1, 0.9, color="#e8f0ff", edgecolor="tab:blue", lw=1)
                try:
                    txt = f"{int(va, 2):02X}"
                except (TypeError, ValueError):
                    txt = str(va)
                if xb - xa > (t1 - t0) / unit / 60:
                    ax.text((xa + xb) / 2, 0.5, txt, ha="center", va="center", fontsize=8)
        ax.set_ylim(-0.2, 1.2)
        ax.set_yticks([])
        ax.set_ylabel(label, rotation=0, ha="right", va="center", fontsize=9)
        for s in ("top", "right", "left"):
            ax.spines[s].set_visible(False)
    axes[-1].set_xlabel("time, ns")
    fig.suptitle(title, fontsize=11)
    fig.tight_layout()
    fig.savefig(out, dpi=150)
    plt.close(fig)
    print("saved", out)


def main():
    vcd, outdir = Path(sys.argv[1]), Path(sys.argv[2])
    outdir.mkdir(parents=True, exist_ok=True)
    c = parse_vcd(vcd)
    tb = "tb_spi_master."
    sig = [
        ("CLK", tb + "clk", "bit"),
        ("RESET_n", tb + "rst_n", "bit"),
        ("start", tb + "start", "bit"),
        ("tx_data", tb + "tx_data", "bus"),
        ("CPOL", tb + "cpol", "bit"),
        ("CPHA", tb + "cpha", "bit"),
        ("SS_n", tb + "ss_n", "bit"),
        ("SCLK", tb + "sclk", "bit"),
        ("MOSI", tb + "mosi", "bit"),
        ("MISO", tb + "miso", "bit"),
        ("rx_valid", tb + "rx_valid", "bit"),
        ("rx_data", tb + "rx_data", "bus"),
        ("busy", tb + "busy", "bit"),
        ("done", tb + "done", "bit"),
    ]
    # find the first frame of each mode: falling edges of ss_n
    ss = c[tb + "ss_n"]
    falls = [t for (t, v), (_, pv) in zip(ss[1:], ss) if v == "0" and pv == "1"]
    frames_per_mode = 6
    for mode in range(4):
        t_start = falls[mode * frames_per_mode]
        plot(c, sig, t_start - 100_000, t_start + 1_600_000,
             f"SPI mode {mode} (CPOL={mode >> 1}, CPHA={mode & 1}): master sends 0xA5, slave answers 0x5A",
             outdir / f"spi_mode{mode}_frame.png")
    # overview: reset + first two frames
    plot(c, [s for s in sig if s[0] not in ("CPOL", "CPHA")], 0, falls[1] + 1_600_000,
         "Reset and first two frames (mode 0): 0xA5 / 0x5A, 0x3C / 0xC3", outdir / "spi_overview.png")


if __name__ == "__main__":
    main()
