# jlib/frontmatter_plot.py
import os
import re
from dataclasses import dataclass
from datetime import date, datetime
from typing import Any, Callable, Optional

import matplotlib.pyplot as plt

from obsidian_vault import in_vault, vault_root

# Relative to the vault the note is in (see obsidian_vault); absolute works too.
NOTES_DIR = "1_Notes/Daily"
THEME_CSS = ".obsidian/themes/pywal-theme/theme.css"


@dataclass
class FieldSpec:
    """Defines how to extract and name one frontmatter field."""

    key: str  # frontmatter key, e.g. "track_slept"
    pattern: str  # regex with one capture group
    parse: Callable[[str], Any]  # convert captured string → value
    name: str = ""  # display name (defaults to key)
    flags: int = re.MULTILINE


@dataclass
class PlotSpec:
    """Defines one subplot panel."""

    field: str  # which FieldSpec.key to plot
    title: str = ""
    ylabel: str = ""
    kind: str = "line"  # "line" | "bar"
    color_key: str = "color-blue"  # theme CSS var name
    formatter: Optional[Callable] = None
    reference: Optional[float] = None  # e.g. 8hr target line
    reference_label: str = ""
    reference_color_key: str = "color-red"


class FrontmatterPlot:
    """
    Generic configurable frontmatter → matplotlib pipeline.
    """

    def __init__(
        self,
        fields: list[FieldSpec],
        panels: list[PlotSpec],
        date_field: Optional[FieldSpec] = None,
        notes_dir: str = NOTES_DIR,
        theme_css: str = THEME_CSS,
        date_range: tuple[Optional[str], Optional[str]] = (None, None),
        include_day: bool = True,
        title: str = "",
        figsize: tuple = (12, 10),
        dpi: int = 150,
        vault: Optional[str] = None,
    ):
        self.vault = vault or vault_root()
        self.notes_dir = in_vault(notes_dir, self.vault)
        self.fields = {f.key: f for f in fields}
        self.panels = panels
        self.date_field = date_field or FieldSpec(
            key="date",
            pattern=r"^date:\s*(\d{4}-\d{2}-\d{2})",
            parse=lambda s: datetime.strptime(s, "%Y-%m-%d").date(),
        )
        self.theme_css = in_vault(theme_css, self.vault) if theme_css else ""
        self.date_range = (
            date.fromisoformat(date_range[0]) if date_range[0] else None,
            date.fromisoformat(date_range[1]) if date_range[1] else None,
        )
        self.title = title
        self.include_day = include_day
        self.figsize = figsize
        self.dpi = dpi
        self._theme = self._load_theme()

    # ── theme ──────────────────────────────────────────────────────────
    def _load_theme(self) -> dict:
        if not self.theme_css or not os.path.exists(self.theme_css):
            return {}
        with open(self.theme_css) as f:
            content = f.read()
        block = re.search(r"\.theme-dark.*?\{(.*?)\}", content, re.DOTALL)
        if not block:
            return {}
        result = {}
        for line in block.group(1).splitlines():
            m = re.match(r"\s*--([\w-]+):\s*(#[0-9a-fA-F]{3,8})", line)
            if m:
                result[m.group(1)] = m.group(2)
        return result

    def _c(self, key: str, fallback: str = "#888888") -> str:
        return self._theme.get(key, fallback)

    def _apply_theme(self):
        bg = self._c("background-primary", "#1e1e1e")
        bg2 = self._c("background-secondary", "#2a2a2a")
        fg = self._c("text-normal", "#bfc0c0")
        muted = self._c("text-muted", "#888888")
        border = self._c("background-modifier-border", "#444444")
        plt.rcParams.update(
            {
                "figure.facecolor": bg,
                "axes.facecolor": bg2,
                "axes.edgecolor": border,
                "axes.labelcolor": fg,
                "axes.titlecolor": fg,
                "xtick.color": muted,
                "xtick.labelsize": 12,
                "ytick.color": muted,
                "ytick.labelsize": 16,
                "text.color": fg,
                "grid.color": border,
                "legend.facecolor": bg2,
                "legend.edgecolor": border,
                "legend.labelcolor": fg,
            }
        )

    # ── parsing ────────────────────────────────────────────────────────
    def _parse_file(self, filepath: str) -> Optional[dict]:
        with open(filepath, encoding="utf-8") as f:
            content = f.read()
        fm_match = re.match(r"^---\n(.*?)\n---", content, re.DOTALL)
        if not fm_match:
            return None
        fm = fm_match.group(1)

        # date first
        dm = re.search(self.date_field.pattern, fm, self.date_field.flags)
        if not dm:
            return None
        row_date = self.date_field.parse(dm.group(1))

        # date filter
        lo, hi = self.date_range
        if lo and row_date < lo:
            return None
        if hi and row_date > hi:
            return None

        row = {"date": row_date}
        if self.include_day:
            # extract day abbreviation from id field (e.g. "2026-05-06-Wed" → "Wed")
            id_m = re.search(
                r'^id:\s*"?\d{4}-\d{2}-\d{2}-([A-Za-z]{3})', fm, re.MULTILINE
            )
            day_abbr = id_m.group(1) if id_m else ""
            row["day_abbr"] = day_abbr

        for key, spec in self.fields.items():
            m = re.search(spec.pattern, fm, spec.flags)
            if not m:
                return None  # skip entries missing any required field
            row[key] = spec.parse(m.group(1))
        return row

    def load_entries(self) -> list[dict]:
        entries = []
        for fname in sorted(os.listdir(self.notes_dir)):
            if fname.endswith(".md"):
                row = self._parse_file(os.path.join(self.notes_dir, fname))
                if row:
                    entries.append(row)
        return entries

    # ── plotting ───────────────────────────────────────────────────────
    def _build_figure(self, entries: list[dict]):
        self._apply_theme()
        bg = self._c("background-primary", "#1e1e1e")

        x = range(len(entries))
        # strip "YYYY-MM-" and append "-ddd"
        xlabels = [
            f"{str(e['date'])[8:]}-{e['day_abbr']}"
            if e.get("day_abbr")
            else str(e["date"])[8:]
            for e in entries
        ]

        fig, axes = plt.subplots(
            len(self.panels),
            1,
            figsize=self.figsize,
            sharex=True,
        )
        if len(self.panels) == 1:
            axes = [axes]

        fig.suptitle(self.title, fontsize=16, fontweight="bold")
        fig.patch.set_facecolor(bg)

        for ax, panel in zip(axes, self.panels):
            color = self._c(panel.color_key, "#6272a4")
            values = [e[panel.field] for e in entries]

            if panel.kind == "bar":
                ax.bar(x, values, color=color, alpha=0.8)
                # overlay line on bars too
                accent = self._c("text-accent", "#827B6D")
                ax.plot(x, values, marker="o", color=accent, linewidth=1.5)
            else:
                ax.plot(x, values, marker="o", color=color, linewidth=2)

            if panel.reference is not None:
                ref_color = self._c(panel.reference_color_key, "#ff5555")
                ax.axhline(
                    y=panel.reference,
                    color=ref_color,
                    linewidth=4,
                    linestyle="--",
                    alpha=0.5,
                    label=panel.reference_label or f"{panel.reference}",
                )
                ax.legend()

            if panel.formatter:
                ax.yaxis.set_major_formatter(plt.FuncFormatter(panel.formatter))

            ax.set_title(panel.title)
            ax.set_ylabel(panel.ylabel)
            ax.grid(True, alpha=0.3)

        axes[-1].set_xticks(list(x))
        axes[-1].set_xticklabels(xlabels)
        plt.tight_layout()
        return fig

    def save(self, path: str):
        entries = self.load_entries()
        fig = self._build_figure(entries)
        fig.savefig(path, dpi=self.dpi, bbox_inches="tight")
        plt.close(fig)
        print(f"Saved {path} ({len(entries)} entries)")

    def show(self):
        entries = self.load_entries()
        fig = self._build_figure(entries)
        # The returned figure is the cell's output; closing it stops the inline
        # backend from drawing it a second time at the end of the cell.
        plt.close(fig)
        return fig
