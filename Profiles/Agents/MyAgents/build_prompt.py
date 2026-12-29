#!/usr/bin/env python3
"""Compile CORE_PROMPT.md + modular SKILL.md files into a single Google AI Studio prompt."""

from __future__ import annotations

import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CORE_FILE = ROOT / "CORE_PROMPT.md"
SKILLS_DIR = ROOT / "skills"
OUT_DIR = ROOT / "dist"

SKILL_ORDER = [
    "mql5-coding-and-events",
    "mql5-ea-trading-safety",
    "mql5-workspace-catalog",
    "mql5-performance-dsp",
    "mql5-mtf-and-sessions",
    "mql5-gui-and-dashboards",
    "mql5-docs-and-qa",
]

PROFILES = {
    "full": SKILL_ORDER,
    "indicator": [
        "mql5-coding-and-events",
        "mql5-workspace-catalog",
        "mql5-performance-dsp",
        "mql5-mtf-and-sessions",
        "mql5-gui-and-dashboards",
        "mql5-docs-and-qa",
    ],
    "engine": [
        "mql5-coding-and-events",
        "mql5-workspace-catalog",
        "mql5-performance-dsp",
    ],
    "ea": [
        "mql5-coding-and-events",
        "mql5-ea-trading-safety",
        "mql5-workspace-catalog",
        "mql5-performance-dsp",
    ],
    "docs": [
        "mql5-workspace-catalog",
        "mql5-docs-and-qa",
    ],
}

FRONTMATTER_RE = re.compile(r"\A---\s*\n.*?\n---\s*\n*", re.DOTALL)
AGENT_ONLY_RE = re.compile(
    r"<!--\s*AGENT_ONLY_START\s*-->.*?<!--\s*AGENT_ONLY_END\s*-->\s*",
    re.DOTALL,
)
H2_RE = re.compile(r"^##\s+", re.MULTILINE)


def strip_frontmatter(text: str) -> str:
    return FRONTMATTER_RE.sub("", text, count=1).strip()


def strip_agent_only(text: str) -> str:
    return AGENT_ONLY_RE.sub("", text).strip()


def demote_headings(text: str) -> str:
    """Shift Markdown headings down one level when nesting a skill under a numbered section."""
    out_lines: list[str] = []
    in_fence = False
    for line in text.splitlines():
        if line.strip().startswith("```"):
            in_fence = not in_fence
            out_lines.append(line)
            continue
        if not in_fence and line.startswith("#"):
            # Skip single-line H1 title if handled by wrapper section
            out_lines.append("#" + line)
        else:
            out_lines.append(line)
    return "\n".join(out_lines)


def build_bundle(profile: str, output_path: Path) -> None:
    if profile not in PROFILES:
        raise ValueError(
            f"Unknown profile '{profile}'. Choose from: {', '.join(PROFILES)}"
        )

    core_text = strip_agent_only(
        strip_frontmatter(CORE_FILE.read_text(encoding="utf-8"))
    )
    sections = [
        core_text,
        f"\n<!-- BUILT FROM MODULAR SKILLS | PROFILE: {profile} -->\n",
    ]

    total_chars = len(core_text)
    print(f"[CORE]    {len(core_text):>6} chars (~{len(core_text) // 4:>5} tok)")

    sec_num = 3
    for skill_name in PROFILES[profile]:
        skill_path = SKILLS_DIR / skill_name / "SKILL.md"
        if not skill_path.is_file():
            raise FileNotFoundError(f"Missing skill file: {skill_path}")

        raw = skill_path.read_text(encoding="utf-8")
        body = strip_agent_only(strip_frontmatter(raw))

        # Remove top H1 title inside SKILL.md so wrapper H2 becomes the single canonical header
        lines = body.splitlines()
        title = skill_name
        if lines and lines[0].startswith("# "):
            title = lines[0][2:].strip()
            body = "\n".join(lines[1:]).lstrip()

        compiled = f"\n---\n\n## {sec_num}. {title}\n\n{demote_headings(body)}\n"
        sections.append(compiled)
        total_chars += len(compiled)
        print(
            f"[SKILL]   {skill_name:<26} {len(compiled):>6} chars (~{len(compiled) // 4:>5} tok)"
        )
        sec_num += 1

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text("\n".join(sections).strip() + "\n", encoding="utf-8")
    print(
        f"\n[DONE]    {output_path} | {total_chars:,} chars (~{total_chars // 4:,} tok)"
    )


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Build single-file AI Studio system prompt."
    )
    parser.add_argument(
        "--profile",
        default="full",
        choices=list(PROFILES.keys()),
        help="Skill profile to bundle (default: full).",
    )
    parser.add_argument(
        "--out",
        type=Path,
        default=None,
        help="Optional custom output file path.",
    )
    args = parser.parse_args()
    default_name = (
        "AI_STUDIO_SYSTEM_PROMPT.md"
        if args.profile == "full"
        else f"AI_STUDIO_SYSTEM_PROMPT_{args.profile}.md"
    )
    build_bundle(args.profile, args.out or (OUT_DIR / default_name))


if __name__ == "__main__":
    main()
