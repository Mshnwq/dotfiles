# jlib/track_score.py
from typing import Any, Optional

from frontmatter_plot import FieldSpec, FrontmatterPlot, PlotSpec


class TrackScorePlot(FrontmatterPlot):
    """
    Pre-wired score tracker for a single numeric frontmatter field.

    Renders one bar+line panel with an optional target reference line.

    Example frontmatter field:
        track_typing_score: 87
    """

    def __init__(
        self,
        key: str,
        target: float,
        score_pattern: str = r"(\d+(?:\.\d+)?)",
        title: Optional[str] = None,
        ylabel: str = "Score",
        color_key: str = "color-green",
        date_range: tuple = (None, None),
        include_day: Optional[bool] = None,
        notes_dir: Optional[str] = None,
        theme_css: Optional[str] = None,
        vault: Optional[str] = None,
        figsize: Optional[tuple] = None,
        dpi: Optional[int] = None,
    ):
        fields = [
            FieldSpec(
                key=key,
                pattern=rf"^{key}:\s*{score_pattern}",
                parse=float,
                name=key,
            ),
        ]

        panels = [
            PlotSpec(
                field=key,
                # title=title or key.replace("_", " ").title(),
                ylabel=ylabel,
                kind="plot",
                color_key=color_key,
                reference=target,
                reference_label=f"{target} target",
            ),
        ]

        kwargs: dict[str, Any] = dict(
            fields=fields,
            panels=panels,
            date_range=date_range,
            title=title or key.replace("_", " ").title(),
        )
        if notes_dir is not None:
            kwargs["notes_dir"] = notes_dir
        if theme_css is not None:
            kwargs["theme_css"] = theme_css
        if vault is not None:
            kwargs["vault"] = vault
        if figsize is not None:
            kwargs["figsize"] = figsize
        if dpi is not None:
            kwargs["dpi"] = dpi
        if include_day is not None:
            kwargs["include_day"] = include_day

        super().__init__(**kwargs)
