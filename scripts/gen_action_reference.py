"""Generate docs/reference/action.md and docs/reference/inputs/*.md from action.yml.

The reference is a build product, not a hand-maintained page: chargate's README and its
generated reference had already drifted about a default before anyone noticed. Run with
``--check`` in CI to fail when the committed file no longer matches the source.
"""

from __future__ import annotations

import argparse
import re
import sys
import textwrap
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
ACTION = ROOT / "action.yml"
OUT = ROOT / "docs" / "reference" / "action.md"
INPUTS_DIR = ROOT / "docs" / "reference" / "inputs"

# The reference is split into one page per job, because one 58 KB table of 117 rows is a
# page nobody can scan. Every input belongs to exactly one group, and render() refuses to
# run when one is missing or listed twice, so a new input in action.yml fails `--check`
# until somebody decides where a reader would look for it.
#
# (slug, title, intro, inputs)
GROUPS: list[tuple[str, str, str, list[str]]] = [
    (
        "mode-and-auth",
        "Mode and authentication",
        "What the run does, and where its token comes from.",
        [
            "mode", "auth-mode", "token-broker-url", "token-broker-fallback-url",
            "oidc-audience", "github-token", "app-id", "app-private-key", "submodules",
            "working-directory", "pr-number", "auto-merge-method",
        ],
    ),
    (
        "versioning",
        "Versioning and environments",
        "How the next version and the target environment are decided.",
        [
            "versioning-tool", "deployment-model", "branch-map", "promote-branch-prefix",
            "promote-target-branch", "create-promotion-pr", "environment", "environments",
            "prerelease-identifiers", "tag-prefix", "create-release", "changelog", "force-bump",
            "version-override", "version-file", "version-file-json-path",
            "version-file-yaml-path", "gitversion-spec", "gitversion-config",
            "gitversion-appsettings-file", "gitversion-appsettings-version-path",
            "release-please-release-type", "release-please-config-file", "suite-manifest",
            "suite-catalog",
        ],
    ),
    (
        "release-branches",
        "Release branches and promotion",
        "Cutting release branches, promoting a prerelease, and the paths a deploy PR writes.",
        [
            "release-branch-versioning", "release-branch-merge-back", "release-branch-cleanup",
            "promote-from", "deploy-paths",
        ],
    ),
    (
        "images",
        "Container images",
        "Building, tagging, promoting and signing images.",
        [
            "image_name", "bake_file", "bake_target", "dockerfile", "detect-image-name",
            "registry", "registry-username", "registry-password", "platforms",
            "build-github-token", "image-skip-existing", "image-commit-tag",
            "image-building-label", "image-sign",
        ],
    ),
    (
        "scanning",
        "Image scanning and SBOM routing",
        "The Trivy scan and the Dependency-Track and DefectDojo sinks.",
        [
            "image-scan", "image-scan-severity", "image-scan-scanners", "image-scan-gate",
            "image-scan-strict", "dependency-track-url", "dependency-track-api-key",
            "dependency-track-project-name", "dependency-track-project-version",
            "dependency-track-project-tags", "dependency-track-auto-create", "defectdojo-url",
            "defectdojo-api-key", "defectdojo-engagement", "defectdojo-product-name",
            "defectdojo-product-type", "defectdojo-engagement-name", "defectdojo-close-old",
        ],
    ),
    (
        "packages",
        "Package publishing and App Store",
        "Publishing language packages and Helm charts, and uploading Apple builds.",
        [
            "publish-package", "package-ecosystem", "aws-role-to-assume", "package-path",
            "package-feed-url", "package-token", "package-username", "dotnet-version",
            "python-version", "node-version", "java-version", "java-distribution",
            "ruby-version", "package-name", "npm-provenance", "pypi-trusted-publishing",
            "helm-app-version", "helm-lint", "helm-sign", "artifacthub-repo-file",
            "artifacthub-api-key-id", "artifacthub-api-key-secret", "artifacthub-org",
            "artifacthub-repository-name", "app-store-archive", "app-store-platform",
            "app-store-issuer-id", "app-store-key-id", "app-store-private-key",
            "testflight-group", "testflight-timeout-minutes",
        ],
    ),
    (
        "governance",
        "Pull request rules, release gates and tickets",
        "Branch naming, issue references, who may release, and project and ticket updates.",
        [
            "issue-reference", "enforce_branch_naming", "extra-branch-prefixes",
            "branch-name-patterns", "admin-required-from", "allowed-release-actors",
            "allowed-release-actors-from", "aggregate-github-projects",
            "move-github-projects-on-release", "github-projects-target-status",
            "github-projects-move-on-environments", "aggregate-clickup-tickets",
        ],
    ),
]

def _plain(chunk: str) -> str:
    """Prose fixes for text outside code spans.

    Published pages carry no em-dashes or en-dashes (the docs voice rule, enforced by the
    audit). action.yml's descriptions are written for `--help` and use them freely, so the
    generator turns a spaced dash into a semicolon and a range dash into a hyphen rather than
    asking every description to change.
    """
    chunk = re.sub(r"\s+[\u2014\u2013]\s+", "; ", chunk)
    chunk = re.sub(r"[\u2014\u2013]", "-", chunk)
    return chunk


def cell(text: str | None) -> str:
    """Collapse whitespace and escape what would otherwise break the table.

    A `|` inside a cell starts a new column. Descriptions here legitimately contain
    them (``auto | uv | pip`` is how the choices read), and unescaped they made
    markdownlint report "Too many cells, extra data will be missing", which is exactly
    what rendered: the tail of every such description was dropped from the page.
    """
    collapsed = re.sub(r"\s+", " ", (text or "").strip()).replace("|", r"\|")

    # Everything below is one lesson learned three times: an action description is prose
    # written for `--help`, and dropping it into a markdown table renders it as markup.
    # Each of these silently DELETED content from the published page rather than looking
    # wrong, which is why they are escaped here rather than fixed per description:
    #
    #   `|`        starts a new column, truncating the row
    #   `<repo>`   parses as an HTML tag and vanishes
    #   `* a`      parses as emphasis, eating the asterisks
    #
    # Escaping happens only OUTSIDE code spans: inside backticks these are already
    # literal, and an escape there renders as the escape.
    parts = collapsed.split("`")
    for i in range(0, len(parts), 2):  # even indexes are outside code spans
        chunk = _plain(parts[i])
        chunk = chunk.replace("<", "&lt;").replace(">", "&gt;")
        chunk = re.sub(r"([*_])", r"\\\1", chunk)
        # A bare URL is valid markdown but escapes the theme's link styling, so give it
        # a code span rather than leaving markdownlint to complain about every one.
        chunk = re.sub(r"(?<!\]\()(?<!`)(https?://[^\s)\]]+)", r"`\1`", chunk)
        parts[i] = chunk
    collapsed = "`".join(parts)

    # An empty cell renders as `|  |`, which markdownlint flags as bad column style and
    # which reads as a missing value rather than a deliberate one.
    return collapsed or "not given"


def default(value: object) -> str:
    return f"`{value}`" if value not in ("", None) else "not set"


def _check_groups(inputs: dict) -> None:
    listed = [name for _, _, _, names in GROUPS for name in names]
    dupes = sorted({n for n in listed if listed.count(n) > 1})
    missing = [n for n in inputs if n not in listed]
    unknown = [n for n in listed if n not in inputs]
    if dupes or missing or unknown:
        raise SystemExit(
            "GROUPS in scripts/gen_action_reference.py is out of step with action.yml: "
            f"missing={missing} unknown={unknown} listed twice={dupes}"
        )


def _input_table(inputs: dict, names: list[str]) -> list[str]:
    lines = ["| Input | Default | Description |", "| --- | --- | --- |"]
    for key in names:
        spec = inputs[key]
        lines.append(
            f"| `{key}` | {default(spec.get('default'))} | {cell(spec.get('description'))} |"
        )
    return lines


def render() -> dict[Path, str]:
    """Every generated page, keyed by its path."""
    action = yaml.safe_load(ACTION.read_text(encoding="utf-8"))
    inputs = action["inputs"]

    assert not any(  # nosec: B101 - generator script, not bytecode-optimised; guards a doc invariant
        spec.get("required") for spec in inputs.values()
    ), "action.yml has a required input; update the prose in render() to match"
    _check_groups(inputs)

    pages: dict[Path, str] = {}
    index = [
        "# Action reference",
        "",
        "<!-- sources: action.yml -->",
        "",
        "Generated by `scripts/gen_action_reference.py` from `action.yml`. Edit the action, not",
        "these pages. For the task-shaped version, see [Using the action](../action.md).",
        "",
        "## Action inputs",
        "",
        f"`MagmaMoose/diatreme@v2` takes {len(inputs)} inputs, and every one is optional. They're",
        "split by job:",
        "",
        "| Page | Inputs | What it covers |",
        "| --- | --- | --- |",
    ]
    for slug, title, intro, names in GROUPS:
        index.append(f"| [{title}](inputs/{slug}.md) | {len(names)} | {intro} |")
        body = [
            f"# {title}",
            "",
            "<!-- sources: action.yml -->",
            "",
            *textwrap.wrap(intro, width=95),
            "",
            "Generated from `action.yml` by `scripts/gen_action_reference.py`. The other input",
            "groups and every output are on the [Action reference](../action.md) page.",
            "",
            *_input_table(inputs, names),
        ]
        # MD047: a file must end with exactly one newline.
        pages[INPUTS_DIR / f"{slug}.md"] = "\n".join(body).rstrip("\n") + "\n"

    index += ["", "## Action outputs", "", "| Output | Description |", "| --- | --- |"]
    for key, spec in action["outputs"].items():
        index.append(f"| `{key}` | {cell(spec.get('description'))} |")
    pages[OUT] = "\n".join(index).rstrip("\n") + "\n"
    return pages


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--check", action="store_true", help="fail if the committed files are stale")
    args = ap.parse_args(argv)

    pages = render()
    if args.check:
        stale = [
            path for path, text in pages.items()
            if not path.is_file() or path.read_text(encoding="utf-8") != text
        ]
        known = set(pages)
        extra = [p for p in INPUTS_DIR.glob("*.md") if p not in known]
        for path in stale + extra:
            print(f"{path.relative_to(ROOT)} is stale. Run: python scripts/gen_action_reference.py")
        if stale or extra:
            return 1
        print("action reference is up to date")
        return 0
    INPUTS_DIR.mkdir(parents=True, exist_ok=True)
    for path, text in pages.items():
        path.write_text(text, encoding="utf-8", newline="\n")
        print(f"wrote {path.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
