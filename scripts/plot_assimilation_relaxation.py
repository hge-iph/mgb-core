"""Regenerate the analytical stage-relaxation figure with Matplotlib."""

from pathlib import Path

import matplotlib.pyplot as plt


def main():
    """Plot normalized storage error for a fixed target and zero physical flux."""
    output = Path(__file__).resolve().parents[1] / "docs/assets/model/assimilation-relaxation.svg"
    plt.rcParams.update({"font.size": 12, "svg.fonttype": "none", "svg.hashsalt": "river-relaxation"})
    figure, axes = plt.subplots(figsize=(7.4, 3.7), layout="constrained")
    steps = range(7)
    for ratio, color, marker in [(0.25, "#39699b", "o"), (1, "#19725e", "s"), (4, "#974619", "^")]:
        remaining_error = [(1 + ratio) ** -step for step in steps]
        axes.plot(steps, remaining_error, marker=marker, label=f"h/τ = {ratio:g}", color=color)
    axes.set(xlabel="Completed routing substeps", ylabel="Fraction of initial storage error",
             xticks=steps, ylim=(-0.025, 1.06))
    axes.spines[["top", "right"]].set_visible(False)
    axes.grid(axis="y", alpha=0.25)
    axes.legend(frameon=False)
    figure.savefig(output, metadata={"Date": None})
    plt.close(figure)
    # Matplotlib emits trailing spaces on multiline SVG paths.
    lines = output.read_text(encoding="utf-8").splitlines()
    output.write_text("\n".join(line.rstrip() for line in lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
