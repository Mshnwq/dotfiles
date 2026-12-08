# jlib/track_time.py
from typing import Any, Optional

import matplotlib.pyplot as plt
from frontmatter_plot import FieldSpec, FrontmatterPlot, PlotSpec


def _to_h(s: str) -> float:
    h, m = map(int, s.split(":"))
    return h + m / 60


def fmt_hour(v, _):
    h = int(v) % 24
    m = int((v % 1) * 60)
    return f"{h:02d}:{m:02d}"


def _parse_duration(row: dict) -> dict:
    """Post-process: compute duration and fix overnight wakeup."""
    end_time = row["end_time"]
    start_time = row["start_time"]
    if end_time < start_time:
        end_time += 24
    row["end_time"] = end_time % 24
    row["duration"] = end_time - start_time
    return row


def _normalize_times(entries: list[dict]) -> list[dict]:
    """
    Normalize: if start_time >= 12, treat it as (start_time - 24)
    so 23:00 → -1.0, 22:30 → -1.5, and 07:20 stays 07:20
    The axis then runs e.g. from -4 to 12 instead of 0 to 24
    """
    for e in entries:
        if e["start_time"] >= 12:
            e["start_time"] -= 24  # e.g. 23.0 → -1.0
    return entries


class TrackTimePlots(FrontmatterPlot):
    """
    Pre-wired sleep tracker. Customise field names, date range, target, etc.
    """

    def __init__(
        self,
        start_key: str,
        end_key: str,
        target_hours: float,
        time_pattern: str = r"(\d{2}:\d{2})",
        start_key_title: str = "Start",
        end_key_title: str = "End",
        date_range=(None, None),
        include_day: Optional[bool] = None,
        title: Optional[str] = None,
        notes_dir: Optional[str] = None,
        theme_css: Optional[str] = None,
        vault: Optional[str] = None,
        figsize: Optional[tuple] = None,
        dpi: Optional[int] = None,
    ):
        fields = [
            FieldSpec(
                key="start_time",
                pattern=rf"^{start_key}:\s*{time_pattern}",
                parse=_to_h,
                name=start_key_title,
            ),
            FieldSpec(
                key="end_time",
                pattern=rf"^{end_key}:\s*{time_pattern}",
                parse=_to_h,
                name=end_key_title,
            ),
        ]
        panels = [
            PlotSpec(
                "end_time",
                title=end_key_title,
                ylabel="Hour",
                kind="line",
                color_key="color-cyan",
                formatter=fmt_hour,
            ),
            PlotSpec(
                "start_time",
                title=start_key_title,
                ylabel="Hour",
                kind="line",
                color_key="color-blue",
                formatter=fmt_hour,
            ),
            PlotSpec(
                "duration",
                title="Duration",
                ylabel="Hours",
                kind="bar",
                color_key="color-green",
                reference=target_hours,
                reference_label=f"{target_hours}hr target",
            ),
        ]
        kwargs: dict[str, Any] = dict(
            fields=fields,
            panels=panels,
            date_range=date_range,
        )
        if notes_dir is not None:
            kwargs["notes_dir"] = notes_dir
        if theme_css is not None:
            kwargs["theme_css"] = theme_css
        if vault is not None:
            kwargs["vault"] = vault
        if title is not None:
            kwargs["title"] = title
        if figsize is not None:
            kwargs["figsize"] = figsize
        if dpi is not None:
            kwargs["dpi"] = dpi
        if include_day is not None:
            kwargs["include_day"] = include_day
        super().__init__(**kwargs)
        self._target = target_hours

    def _parse_file(self, filepath):
        row = super()._parse_file(filepath)
        if row:
            row = _parse_duration(row)
        return row


class TrackTimePlot(FrontmatterPlot):
    """
    Pre-wired sleep tracker — single panel, dual y-axis.
    Left axis : start time + end time (HH:MM)
    Right axis: duration + target reference line
    """

    def __init__(
        self,
        start_key: str,
        end_key: str,
        target_hours: float,
        time_pattern: str = r"(\d{2}:\d{2})",
        start_key_title: str = "Start",
        end_key_title: str = "End",
        date_range=(None, None),
        include_day: Optional[bool] = None,
        title: Optional[str] = None,
        notes_dir: Optional[str] = None,
        theme_css: Optional[str] = None,
        vault: Optional[str] = None,
        figsize: Optional[tuple] = None,
        dpi: Optional[int] = None,
    ):
        self.start_key_title = start_key_title
        self.end_key_title = end_key_title
        fields = [
            FieldSpec(
                key="start_time",
                pattern=rf"^{start_key}:\s*{time_pattern}",
                parse=_to_h,
                name=start_key_title,
            ),
            FieldSpec(
                key="end_time",
                pattern=rf"^{end_key}:\s*{time_pattern}",
                parse=_to_h,
                name=end_key_title,
            ),
        ]
        # panels is required by parent but unused — we override _build_figure
        kwargs: dict[str, Any] = dict(
            fields=fields,
            panels=[],  # unused
            date_range=date_range,
        )
        if notes_dir is not None:
            kwargs["notes_dir"] = notes_dir
        if theme_css is not None:
            kwargs["theme_css"] = theme_css
        if vault is not None:
            kwargs["vault"] = vault
        if title is not None:
            kwargs["title"] = title
        if figsize is not None:
            kwargs["figsize"] = figsize
        if dpi is not None:
            kwargs["dpi"] = dpi
        if include_day is not None:
            kwargs["include_day"] = include_day
        super().__init__(**kwargs)
        self._target = target_hours

    # ── parsing ────────────────────────────────────────────────────────
    def _parse_file(self, filepath):
        row = super()._parse_file(filepath)
        if row:
            row = _parse_duration(row)
        return row

    # ── plotting ───────────────────────────────────────────────────────
    def _build_figure(self, entries: list[dict]):

        # formatter wraps negatives: -1.0 → "23:00"
        def fmt_hour_wrapped(v, _):
            h = int(v) % 24
            m = int(round((v % 1) * 60))
            return f"{h:02d}:{m:02d}"

        self._apply_theme()
        bg = self._c("background-primary", "#1e1e1e")

        entries = _normalize_times(entries)  # set proper axis origin

        x = range(len(entries))
        xlabels = [
            f"{str(e['date'])[8:]}-{e['day_abbr']}"
            if e.get("day_abbr")
            else str(e["date"])[8:]
            for e in entries
        ]

        start_times = [e["start_time"] for e in entries]
        end_times = [e["end_time"] for e in entries]
        durations = [e["duration"] for e in entries]

        fig, ax_time = plt.subplots(figsize=self.figsize)
        fig.patch.set_facecolor(bg)

        # ── left axis: start & end times ──────────────────────────────
        c_end = self._c("color-cyan", "#8be9fd")
        c_start = self._c("color-blue", "#6272a4")

        ln_end = ax_time.plot(
            x,
            end_times,
            marker="o",
            color=c_end,
            linewidth=2,
            label=self.end_key_title,
        )
        ln_start = ax_time.plot(
            x,
            start_times,
            marker="o",
            color=c_start,
            linewidth=2,
            label=self.start_key_title,
        )

        # ax_time.yaxis.set_major_formatter(plt.FuncFormatter(fmt_hour))
        ax_time.yaxis.set_major_formatter(plt.FuncFormatter(fmt_hour_wrapped))
        ax_time.set_ylabel("Time (HH:MM)")
        ax_time.grid(True, alpha=0.3)

        # ── right axis: duration + target ─────────────────────────────
        ax_dur = ax_time.twinx()
        c_dur = self._c("color-green", "#50fa7b")
        c_target = self._c("color-red", "#ff5555")

        ln_dur = ax_dur.plot(
            x,
            durations,
            marker="s",
            color=c_dur,
            linewidth=4,
            linestyle="--",
            label="Duration",
        )
        ln_target = ax_dur.axhline(
            y=self._target,
            color=c_target,
            linewidth=5,
            linestyle=":",
            alpha=0.8,
            label=f"{self._target}hr target",
        )

        ax_dur.set_ylabel("Duration (hours)")

        # ── x axis ────────────────────────────────────────────────────
        ax_time.set_xticks(list(x))
        ax_time.set_xticklabels(xlabels)

        # ── two legends ───────────────────────────────────────────────────────
        left_lines = ln_end + ln_start
        right_lines = ln_dur + [ln_target]

        ax_time.legend(
            left_lines, [l.get_label() for l in left_lines], loc="upper left"
        )
        ax_dur.legend(
            right_lines, [l.get_label() for l in right_lines], loc="upper right"
        )

        fig.suptitle(self.title, fontsize=16, fontweight="bold")
        plt.tight_layout()
        return fig
