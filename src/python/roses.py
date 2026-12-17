"""
Wind-rose plots used in the paper (Figs. 1, 3, S.5 and S.6).

A wind rose here is a polar plot in which every (wind speed, wind direction) bin is drawn as
an annular sector, coloured by a value for that bin. North is at the top, directions run
clockwise and give the direction the wind comes FROM; the radius is the wind speed.

The drawing order and styling are kept exactly as used for the paper, so that the figures
are pixel-identical to the published ones (with the matplotlib versions in the README).
"""
import matplotlib

matplotlib.use("Agg")
import matplotlib.collections as mcoll
import matplotlib.pyplot as plt
import numpy as np
from matplotlib.cm import ScalarMappable
from matplotlib.colors import Normalize
from scipy.interpolate import interp1d

pi = np.pi
plt.rcParams["text.usetex"] = False
plt.rcParams["mathtext.fontset"] = "cm"
plt.rcParams["mathtext.default"] = "rm"
plt.rcParams["font.family"] = "serif"

TXT = "black"
BG = "white"
COMPASS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
COMPASS_TICKS = [0, pi / 4, pi / 2, 3 * pi / 4, pi, 5 * pi / 4, 3 * pi / 2, 7 * pi / 4]


def _polar_axes(ax, fontsize=None):
    """Common styling of the polar axes: compass labels, speed rings every 5 m/s up to 25 m/s."""
    ax.set_facecolor(BG)
    ax.set_theta_zero_location("N")
    ax.set_theta_direction(-1)
    ax.set_rlim(0, 25)
    ax.set_xlim(0, 2 * pi)
    ax.set_xticks(COMPASS_TICKS)
    kw = {} if fontsize is None else {"fontsize": fontsize}
    ax.set_xticklabels(COMPASS, **kw)
    ax.set_rticks([0, 5, 10, 15, 20, 25])
    ax.set_yticklabels(["", "5", "", "15", "", "25 m/s"], **kw)
    ax.set_rlabel_position(22.5)


def _grid_and_background(ax, wd_bw, title=None):
    ax.set_title(title, pad=30, color=TXT)
    ax.spines["polar"].set_visible(False)
    for label in ax.get_xticklabels() + ax.get_yticklabels():
        label.set_color(TXT)
    ax.yaxis.grid(True, color=TXT)
    ax.xaxis.grid(False)
    ax.plot([])
    for tick in COMPASS_TICKS:
        ax.plot([tick, tick], [0, 30], color=TXT, linewidth=1)
    # light grey background in every direction bin (bins without data stay grey)
    for wd in range(0, 360, wd_bw):
        ax.bar(x=np.deg2rad(wd + wd_bw / 2), height=30, width=np.deg2rad(wd_bw), bottom=0, color="lightgrey")


def lookup_table_rose(ws_low, ws_high, wd_low, values, wd_bw, label, out_path,
                      sector=(180, 315), ws_range=(5, 20)):
    """
    Fig. 1: rose of a lookup-table quantity (variable-width speed bins of a fixed number of
    samples). Only bins inside the wake `sector` and `ws_range` with non-negative values set
    the colour scale; the area outside the sector/speed range is greyed out, as in the paper.
    The grey overlay is hard-wired for the SW sector (180-315 deg) used in the paper.
    """
    fig = plt.figure()
    fig.set_facecolor(BG)
    ax = fig.add_subplot(111, polar=True)
    _polar_axes(ax)
    ax.tick_params(axis="x", labelsize=16)
    ax.tick_params(axis="y", labelsize=16)

    # (the grey background is added after the colour scale; this order affects the pixels)
    ax.set_title(None, pad=30, color=TXT)
    ax.spines["polar"].set_visible(False)
    for lab in ax.get_xticklabels() + ax.get_yticklabels():
        lab.set_color(TXT)
    ax.yaxis.grid(True, color=TXT)
    ax.xaxis.grid(False)
    ax.plot([])
    for tick in COMPASS_TICKS:
        ax.plot([tick, tick], [0, 30], color=TXT, linewidth=1)

    values = list(values)
    in_zone = [v for lo, wd, v in zip(ws_low, wd_low, values)
               if not (lo < ws_range[0] or lo > ws_range[1] or wd > sector[1] or wd < sector[0] or v < 0)]
    cmap = plt.get_cmap("viridis")
    norm = Normalize(vmin=np.nanmin(in_zone), vmax=np.nanmax(in_zone))
    cmap.set_bad(color="lightgrey")

    for wd in range(0, 360, wd_bw):
        ax.bar(x=np.deg2rad(wd + wd_bw / 2), height=30, width=np.deg2rad(wd_bw), bottom=0, color="lightgrey")

    sm = ScalarMappable(cmap=cmap, norm=Normalize(vmin=np.nanmin(in_zone), vmax=np.nanmax(in_zone)))
    extend = "min" if np.nanmin(values) < 0 else "neither"
    cbar = fig.colorbar(sm, ax=ax, orientation="vertical", pad=0.1, extend=extend)

    for lo, hi, wd, v in zip(ws_low, ws_high, wd_low, values):
        ax.bar(x=np.deg2rad(wd + wd_bw / 2), height=hi - lo, width=np.deg2rad(wd_bw), bottom=lo, color=cmap(norm(v)))

    # grey out everything outside the SW sector and outside 5-20 m/s
    for wd in range(-45, 180, wd_bw):
        ax.bar(x=np.deg2rad(wd + wd_bw / 2), height=15, width=np.deg2rad(wd_bw), bottom=5, color="lightgrey")
    for wd in range(0, 360, wd_bw):
        ax.bar(x=np.deg2rad(wd + wd_bw / 2), height=5, width=np.deg2rad(wd_bw), bottom=0, color="lightgrey")
        ax.bar(x=np.deg2rad(wd + wd_bw / 2), height=10, width=np.deg2rad(wd_bw), bottom=20, color="lightgrey")

    for lab in cbar.ax.get_yticklabels():
        lab.set_color(TXT)
    cbar.ax.set_ylabel(label, color=TXT, fontsize=16)
    cbar.ax.tick_params(axis="y", labelsize=16)
    plt.savefig(out_path, dpi=300, bbox_inches="tight", transparent=True)
    plt.close(fig)


def binned_rose(stats, column, label, ws_bw, wd_bw, out_path, min_freq=100, transparent=False):
    """
    Figs. S.5 and S.6: rose of a quantity averaged over fixed (ws_bw x wd_bw) bins of the
    historical wind data. Bins with fewer than `min_freq` hours are not shown.
    `stats` is a DataFrame with columns ws_low, wd_low, freq and `column`. These figures have a
    white (not transparent) background, as in the paper.
    """
    fig = plt.figure()
    fig.set_facecolor(BG)
    ax = fig.add_subplot(111, polar=True)
    _polar_axes(ax)
    ax.tick_params(axis="x", labelsize=16)
    ax.tick_params(axis="y", labelsize=16)
    ax.set_title(None, pad=30, color=TXT)
    ax.spines["polar"].set_visible(False)
    for lab in ax.get_xticklabels() + ax.get_yticklabels():
        lab.set_color(TXT)
    ax.yaxis.grid(True, color=TXT)
    ax.xaxis.grid(False)
    ax.plot([])
    for tick in COMPASS_TICKS:
        ax.plot([tick, tick], [0, 30], color=TXT, linewidth=1)

    shown = stats[stats.freq >= min_freq]
    cmap = plt.get_cmap("viridis")
    norm = Normalize(vmin=np.nanmin(shown[column]), vmax=np.nanmax(shown[column]))
    cmap.set_bad(color="lightgrey")
    for wd in range(0, 360, wd_bw):
        ax.bar(x=np.deg2rad(wd + wd_bw / 2), height=30, width=np.deg2rad(wd_bw), bottom=0, color="lightgrey")
    cbar = fig.colorbar(ScalarMappable(cmap=cmap, norm=norm), ax=ax, orientation="vertical", pad=0.1)
    for lo, wd, v in zip(shown.ws_low, shown.wd_low, shown[column]):
        ax.bar(x=np.deg2rad(wd + wd_bw / 2), height=ws_bw, width=np.deg2rad(wd_bw), bottom=lo, color=cmap(norm(v)))
    for lab in cbar.ax.get_yticklabels():
        lab.set_color(TXT)
    cbar.ax.set_ylabel(label, color=TXT, fontsize=16)
    cbar.ax.tick_params(axis="y", labelsize=16)
    plt.savefig(out_path, dpi=300, bbox_inches="tight", transparent=transparent)
    plt.close(fig)


def _colored_line(x, y, ax, cmap, norm, lw=3, n_points=200):
    """Line whose colour follows its (linearly interpolated) y value."""
    xs = np.linspace(min(x), max(x), n_points)
    ys = interp1d(x, y, kind="linear")(xs)
    points = np.array([xs, ys]).T.reshape(-1, 1, 2)
    segments = np.concatenate([points[:-1], points[1:]], axis=1)
    lc = mcoll.LineCollection(segments, cmap=cmap, norm=norm)
    lc.set_array(ys)
    lc.set_linewidth(lw)
    ax.add_collection(lc)
    return lc


def dual_rose(stats, column, label, ws_bw, wd_bw, out_path, min_freq=100, sector=(225, 240),
              pez_column="av_PEZ_price"):
    """
    Fig. 3: left, rose of `column` over (ws_bw x wd_bw) bins (bins with < `min_freq` hours
    hidden); right, the same quantity as a function of wind speed for the direction bin whose
    centre lies in `sector` (225-240 deg: wind from the PEZ). For column "freq" the right panel
    is a bar chart; for "av_norm_price" the PEZ-adjusted price (`pez_column`) is added in black.
    """
    fig = plt.figure(figsize=(10, 4))
    fig.set_facecolor(BG)
    cax = fig.add_axes([0.17, 0, 0.3, 1])
    ax = fig.add_axes([0, 0, 0.35, 1], projection="polar")
    ax2 = fig.add_axes([0.51, 0, 0.45, 1])
    ax2.set_facecolor(BG)
    _polar_axes(ax, fontsize=15)
    _grid_and_background(ax, wd_bw)

    shown = stats[stats.freq >= min_freq]
    cmap = plt.get_cmap("viridis")
    norm = Normalize(vmin=np.nanmin(shown[column]), vmax=np.nanmax(shown[column]))
    cmap.set_bad(color="white")
    cbar = fig.colorbar(ScalarMappable(cmap=cmap, norm=norm), ax=cax, orientation="vertical")
    cbar.set_ticklabels([])
    for lo, wd, v in zip(shown.ws_low, shown.wd_low, shown[column]):
        ax.bar(x=np.deg2rad(wd + wd_bw / 2), height=ws_bw, width=np.deg2rad(wd_bw), bottom=lo, color=cmap(norm(v)))
    for lab in cbar.ax.get_yticklabels():
        lab.set_color(TXT)
    cbar.ax.set_ylabel(label, color=TXT, fontsize=17)
    cbar.ax.yaxis.set_label_position("left")

    fig.canvas.draw()
    pos_cbar = cbar.ax.get_position()
    pos_ax2 = ax2.get_position()
    ax2.set_position([pos_ax2.x0, pos_cbar.y0, pos_ax2.width, pos_cbar.height])

    # right panel: one direction bin as a function of wind speed
    sel = stats[(stats.wd_low + wd_bw / 2 >= sector[0]) & (stats.wd_low + wd_bw / 2 < sector[1])]
    sel = sel.sort_values("ws_low")
    ws_vals = list(sel.ws_low + ws_bw / 2)
    if column == "freq":
        vals = list(sel.freq.astype(float))
        ax2.bar(ws_vals, vals, width=2, color=cmap(norm(np.array(vals))))
    else:
        ok = sel.freq >= min_freq
        vals = list(np.where(ok, sel[column], np.nan))
        vals2 = list(np.where(ok, sel[pez_column], np.nan))
        _colored_line(ws_vals, vals, ax2, cmap, norm, lw=3)
        if column == "av_norm_price":
            ax2.plot(ws_vals, vals2, color="black", linestyle="solid", linewidth=3)
            box = dict(fc="white", ec="white", alpha=1)
            arrow = dict(arrowstyle="-", color="black", lw=1.5)
            ax2.annotate("PEZ adjusted\nprice", xy=(ws_vals[4], vals2[4]), xytext=(ws_vals[2] - 0.1, vals2[4]),
                         color="black", fontsize=12, ha="center", va="center", bbox=box, arrowprops=arrow)
            ax2.annotate("Reference\nprice", xy=(ws_vals[4], vals[4]), xytext=(ws_vals[6] + 0.1, vals[4] + 0.05),
                         color="black", fontsize=12, ha="center", va="center", bbox=box, arrowprops=arrow)

    ax2.set_xlim(0, 25)
    ax2.set_ylim(norm.vmin, norm.vmax)
    ax2.spines["top"].set_visible(False)
    ax2.spines["right"].set_visible(False)
    ax2.xaxis.grid(True)
    ax2.tick_params(axis="x", labelsize=15)
    if column == "av_abs_en_loss_2430":
        ax2.set_yticks([0, 100, 200, 300, 400, 500])
        ax2.set_yticklabels(["0  ", "100", "200", "300", "400", "500"])
    elif column == "freq":
        ax2.set_yticks([200, 400, 600, 800, 1000, 1200, 1400])
        ax2.set_yticklabels(["200 ", "400 ", "600 ", "800 ", "1000", "1200", "1400"])
    else:
        ax2.set_yticks([0.5, 0.6, 0.7, 0.8, 0.9, 1.0, 1.1])
        ax2.set_yticklabels(["0.5 ", "0.6 ", "0.7 ", "0.8 ", "0.9 ", "1.0 ", "1.1 "])
    cax.set_xticks([])
    cax.set_yticks([])
    for spine in cax.spines.values():
        spine.set_visible(False)
    ax2.tick_params(axis="y", labelsize=14 if column == "freq" else 15)
    plt.savefig(out_path, dpi=300, bbox_inches="tight", transparent=True)
    plt.close(fig)
