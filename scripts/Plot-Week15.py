"""Optional Windows chart for the Week 15 report. Requires Matplotlib and Microsoft YaHei."""
import argparse
import csv
from collections import Counter
from pathlib import Path

import matplotlib as mpl
from matplotlib.figure import Figure

root = Path(__file__).resolve().parents[1]
folder = root / "result/week15"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("output", type=Path, nargs="?", default=root / "output/week15/daily-sales.png")
target = parser.parse_args().output
target.parent.mkdir(parents=True, exist_ok=True)
with (folder / "dataset.csv").open(encoding="utf-8", newline="") as data:
    rows = list(csv.DictReader(data))
daily, kinds = Counter(), {}
for row in rows:
    day = row["sales_date"]
    daily[day] += int(row["sales_qty"])
    kinds[day] = row["day_type"]
dates = sorted(daily)
split = dates.index(min(r["sales_date"] for r in rows if r["split"] == "test"))
peak = max(dates, key=daily.get)
closed = dates.index("2026-11-05")
palette = {"工作日": "#187d79", "周末": "#4869bc", "节假日": "#dc682d"}
ink, muted = "#162d48", "#4c6279"
mpl.rcParams.update({"font.family": "Microsoft YaHei", "text.color": ink, "font.size": 12})
fig = Figure(figsize=(14, 5.6), dpi=120, facecolor="white")
ax = fig.add_axes([0.062, 0.18, 0.907, 0.60])
fig.text(0.04, 0.89, "奶茶店每日销量", fontsize=23, fontweight="bold")
fig.text(0.04, 0.82, f"2026 年 9 月 13 日至 12 月 11 日，6 款茶饮合计 {sum(daily.values()):,} 杯（模拟数据）",
         fontsize=12, color=muted)
for i, (kind, color) in enumerate(palette.items()):
    group = [daily[d] for d in dates if kinds[d] == kind]
    x = 0.56 + 0.145 * i
    fig.text(x, 0.89, "■", color=color, fontsize=16)
    fig.text(x + 0.022, 0.89, kind, fontsize=13, fontweight="bold")
    fig.text(x + 0.022, 0.83, f"日均 {sum(group)/len(group):.2f} 杯", fontsize=11, color=muted)
ax.axvspan(split - 0.5, len(dates) - 0.5, color="#edf3fc", lw=0)
ax.axvline(split - 0.5, color="#536688", lw=1, ls=(0, (4, 3)))
ax.bar(range(len(dates)), [daily[d] for d in dates], width=0.78,
       color=[palette[kinds[d]] for d in dates], zorder=3)
ax.text(split - 1.6, 110, f"训练集  {split} 天", ha="right", color=muted, fontsize=12)
ax.text(split + 0.7, 110, f"测试集  {len(dates)-split} 天", color=ink, fontsize=12, fontweight="bold")
ax.text(dates.index(peak), daily[peak] + 4, f"{peak[5:].replace('-', '/')}  峰值 {daily[peak]} 杯",
        ha="center", color="#ac4215")
ax.scatter(closed, 0, color=ink, s=32, clip_on=False, zorder=5)
ax.annotate("11/05  休店", (closed, 0), xytext=(closed, 92), ha="center", color=ink,
            arrowprops=dict(arrowstyle="-", linestyle=":", color=ink))
ticks = [0, 12, 18, 27, 37, 49, 60, split, 79, len(dates)-1]
ax.set(ylim=(0, 121), xlim=(-0.5, len(dates)-0.5), yticks=range(0, 101, 20))
ax.set_xticks(ticks, [dates[i][5:].replace("-", "/") for i in ticks])
ax.spines[:].set_visible(False)
ax.tick_params(length=0, pad=9, labelsize=11, colors=muted)
ax.grid(axis="y", color="#dce4ea", lw=0.8)
fig.text(0.04, 0.032, "按订单完成日汇总明细杯数。调休上班计入工作日，11 月 24 日起为测试集。", color=muted, fontsize=11)
fig.savefig(target, metadata={"Software": None})
