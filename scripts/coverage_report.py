#!/usr/bin/env python3
"""Prints the line coverage of an Xcode result bundle as Markdown.

Usage: coverage_report.py <path to .xcresult> [base ref] [minimum percent]

The report lists the total of each target and a table of files. With a base ref,
diff-cover adds the coverage of the lines under Something/ changed since the
merge base with that ref, skipping the globs of .coverage-ignore. With a minimum
too, the script exits with status 3 when those lines fall below it. An empty
base ref or minimum counts as absent, so that a caller can pass an unset
variable.
"""

import json
import os
import re
import subprocess
import sys
import tempfile
from collections.abc import Sequence
from dataclasses import dataclass
from enum import IntEnum
from pathlib import Path
from typing import NotRequired, TypedDict, assert_never

USAGE = "usage: coverage_report.py <path to .xcresult> [base ref] [minimum percent]"
MINIMUM_PATTERN = re.compile(r"100|[1-9]?[0-9]", re.ASCII)


class ExitStatus(IntEnum):
    SUCCESS = 0
    FAILURE = 1
    USAGE = 2
    # The changed lines fall below the minimum. CI checks this value.
    BELOW_MINIMUM = 3


class UsageError(Exception):
    """A command line that parse_options rejects. The message is ready to print."""


@dataclass(frozen=True)
class TotalsOnly:
    """Report the total coverage without the changed lines."""


@dataclass(frozen=True)
class ChangedLines:
    """Also report the lines changed since the merge base with base_ref."""

    base_ref: str


@dataclass(frozen=True)
class GatedChangedLines:
    """Also report the changed lines, and fail when their coverage falls below minimum."""

    base_ref: str
    # A whole percent from 0 to 100.
    minimum: int


type ReportRequest = TotalsOnly | ChangedLines | GatedChangedLines


@dataclass(frozen=True)
class Options:
    # Absolute.
    result_bundle: Path
    request: ReportRequest


class XccovTotal(TypedDict):
    """A target or a file in `xccov view --report --json`."""

    name: str
    lineCoverage: float
    coveredLines: int
    executableLines: int


class XccovLine(TypedDict):
    """A line in `xccov view --archive --json`."""

    line: int
    isExecutable: bool
    # Left out for a line that is not executable.
    executionCount: NotRequired[int]


@dataclass(frozen=True)
class CoverageTotal:
    """The line coverage of a target or of a file."""

    name: str
    # The covered share of the executable lines, from 0 to 1.
    line_coverage: float
    covered_lines: int
    executable_lines: int


@dataclass(frozen=True)
class CoverageSummary:
    """The targets of `xccov view --report --json`, each with its files."""

    targets: list[CoverageTotal]
    files: list[CoverageTotal]


@dataclass(frozen=True)
class LineCounts:
    """The changed lines that diff-cover counts, all of them executable."""

    executable: int
    uncovered: int


@dataclass(frozen=True)
class ChangedLinesReport:
    markdown: str
    counts: LineCounts


@dataclass(frozen=True)
class Report:
    lines: list[str]
    exit_status: ExitStatus


@dataclass(frozen=True)
class Verdict:
    message: str
    is_below: bool


def main(arguments: Sequence[str]) -> int:
    """Prints the report that arguments ask for, and returns the status to exit with."""
    try:
        options = parse_options(arguments, Path.cwd())
    except UsageError as error:
        print(error, file=sys.stderr)
        return ExitStatus.USAGE
    try:
        report = build_report(options)
    except (subprocess.CalledProcessError, OSError, ValueError, KeyError) as error:
        print(f"coverage_report.py: {error}", file=sys.stderr)
        return ExitStatus.FAILURE
    sys.stdout.write("\n".join(report.lines) + "\n")
    return report.exit_status


def build_report(options: Options) -> Report:
    summary = parse_coverage_summary(run_xccov(["--report", "--json", str(options.result_bundle)]))
    totals = ["## Unit Test Coverage", "", *render_target_totals(summary)]
    file_table = ["", *render_file_table(summary)]
    request = options.request
    match request:
        case TotalsOnly():
            return Report(lines=totals + file_table, exit_status=ExitStatus.SUCCESS)
        case ChangedLines(base_ref):
            changed_lines = measure_bundle_changes(options.result_bundle, base_ref)
            lines = [*totals, "", *demote_headings(changed_lines.markdown), *file_table]
            return Report(lines=lines, exit_status=ExitStatus.SUCCESS)
        case GatedChangedLines(base_ref, minimum):
            changed_lines = measure_bundle_changes(options.result_bundle, base_ref)
            verdict = judge_minimum(changed_lines.counts, minimum)
            lines = [
                *totals,
                "",
                *demote_headings(changed_lines.markdown),
                "",
                verdict.message,
                *file_table,
            ]
            status = ExitStatus.BELOW_MINIMUM if verdict.is_below else ExitStatus.SUCCESS
            return Report(lines=lines, exit_status=status)
        case _:
            assert_never(request)


def measure_bundle_changes(result_bundle: Path, base_ref: str) -> ChangedLinesReport:
    """Measures the changed lines with the line coverage of result_bundle."""
    repository_root = find_repository_root()
    archive_json = run_xccov(["--archive", "--json", str(result_bundle)])
    lcov = convert_to_lcov(archive_json, repository_root)
    return measure_changed_lines(lcov, base_ref, repository_root)


def parse_options(arguments: Sequence[str], current_directory: Path) -> Options:
    """Parses the command line without the program name. Raises UsageError."""
    if not 1 <= len(arguments) <= 3:
        raise UsageError(USAGE)
    base_ref = arguments[1] if len(arguments) > 1 else ""
    minimum_text = arguments[2] if len(arguments) > 2 else ""
    if minimum_text and not MINIMUM_PATTERN.fullmatch(minimum_text):
        raise UsageError(
            f"error: the minimum percent must be an integer from 0 to 100: {minimum_text}"
        )
    if minimum_text and not base_ref:
        raise UsageError("error: the minimum percent needs a base ref to measure the changed lines")
    request: ReportRequest
    if not base_ref:
        request = TotalsOnly()
    elif not minimum_text:
        request = ChangedLines(base_ref=base_ref)
    else:
        request = GatedChangedLines(base_ref=base_ref, minimum=int(minimum_text))
    result_bundle = Path(os.path.normpath(current_directory / arguments[0]))
    return Options(result_bundle=result_bundle, request=request)


def run_xccov(arguments: Sequence[str]) -> str:
    """Returns the standard output of `xcrun xccov view` with arguments."""
    return run_command(["xcrun", "xccov", "view", *arguments], Path.cwd())


def run_command(arguments: Sequence[str], directory: Path) -> str:
    """Returns the standard output. Raises CalledProcessError for a nonzero status."""
    return subprocess.run(
        arguments, cwd=directory, check=True, stdout=subprocess.PIPE, text=True
    ).stdout


def find_repository_root() -> Path:
    return Path(run_command(["git", "rev-parse", "--show-toplevel"], Path.cwd()).rstrip("\n"))


def parse_coverage_summary(report_json: str) -> CoverageSummary:
    """Parses `xccov view --report --json`. Raises KeyError or ValueError when malformed."""
    targets = json.loads(report_json)["targets"]
    return CoverageSummary(
        targets=[parse_total(target) for target in targets],
        files=[parse_total(file) for target in targets for file in target["files"]],
    )


def parse_total(total: XccovTotal) -> CoverageTotal:
    return CoverageTotal(
        name=total["name"],
        line_coverage=float(total["lineCoverage"]),
        covered_lines=total["coveredLines"],
        executable_lines=total["executableLines"],
    )


def format_percent(covered: int, executable: int) -> str:
    """Returns covered / executable as a percent with one decimal place, such as `9.0%`.

    Integer arithmetic rounds half up exactly, where a float share such as 0.5005 sits
    just below the half. The fixed decimal place lines up a right-aligned column of
    percentages. No executable lines count as 0.0%.
    """
    if executable == 0:
        return "0.0%"
    permille = (2000 * covered + executable) // (2 * executable)
    return f"{permille // 10}.{permille % 10}%"


def render_target_totals(summary: CoverageSummary) -> list[str]:
    return [
        f"**{target.name}**: {format_percent(target.covered_lines, target.executable_lines)}"
        f" ({target.covered_lines} / {target.executable_lines} lines)"
        for target in summary.targets
    ]


def render_file_table(summary: CoverageSummary) -> list[str]:
    """Returns a collapsible table of the files, least covered first."""
    files = sorted(summary.files, key=lambda file: (file.line_coverage, file.name))
    rows = [
        f"| {file.name} | {format_percent(file.covered_lines, file.executable_lines)}"
        f" | {file.covered_lines} / {file.executable_lines} |"
        for file in files
    ]
    return [
        "<details>",
        "<summary>Coverage by file</summary>",
        "",
        "| File | Coverage | Covered lines |",
        "| --- | ---: | ---: |",
        *rows,
        "",
        "</details>",
    ]


def convert_to_lcov(archive_json: str, repository_root: Path) -> str:
    """Converts `xccov view --archive --json` to LCOV, the input of diff-cover.

    The paths become relative to repository_root, as git names them.
    """
    lines_by_file: dict[str, list[XccovLine]] = json.loads(archive_json)
    records: list[str] = []
    for absolute_path, lines in lines_by_file.items():
        relative_path = os.path.relpath(absolute_path, repository_root)
        hits = [
            f"DA:{line['line']},{line.get('executionCount', 0)}"
            for line in lines
            if line["isExecutable"]
        ]
        records += [f"SF:{relative_path}", *hits, "end_of_record"]
    return "\n".join(records) + "\n"


def read_ignore_globs(text: str) -> list[str]:
    """Reads one glob per line of .coverage-ignore, skipping blanks and `#` comments."""
    globs = (line.strip() for line in text.splitlines())
    return [glob for glob in globs if glob and not glob.startswith("#")]


def measure_changed_lines(lcov: str, base_ref: str, repository_root: Path) -> ChangedLinesReport:
    """Runs diff-cover on the lines under Something/ changed since the merge base with base_ref."""
    ignore_file = repository_root / ".coverage-ignore"
    globs = read_ignore_globs(ignore_file.read_text()) if ignore_file.exists() else []
    with tempfile.TemporaryDirectory() as work_directory:
        lcov_file = Path(work_directory, "coverage.lcov")
        markdown_file = Path(work_directory, "diff-cover.md")
        json_file = Path(work_directory, "diff-cover.json")
        lcov_file.write_text(lcov)
        # diff-cover matches --exclude with fnmatch, whose * also matches /, as the comment
        # of .coverage-ignore promises. --include is a recursive glob instead, resolved
        # against the current directory, so it needs ** and the repository root.
        run_command(
            [
                "diff-cover", str(lcov_file), "--quiet", f"--compare-branch={base_ref}",
                "--include", "Something/**", *(["--exclude", *globs] if globs else []),
                "--format", f"markdown:{markdown_file},json:{json_file}",
            ],
            repository_root,
        )  # fmt: skip
        return ChangedLinesReport(
            markdown=markdown_file.read_text(),
            counts=read_line_counts(json_file.read_text()),
        )


def read_line_counts(diff_cover_json: str) -> LineCounts:
    """Reads the counts of a diff-cover JSON report. Raises ValueError without them."""
    report = json.loads(diff_cover_json)
    executable = report.get("total_num_lines")
    uncovered = report.get("total_num_violations")
    if not isinstance(executable, int) or not isinstance(uncovered, int):
        raise ValueError(f"no line counts in the diff-cover report: {diff_cover_json[:200]}")
    return LineCounts(executable=executable, uncovered=uncovered)


def demote_headings(markdown: str) -> list[str]:
    """Moves the headings of diff-cover below the "Unit Test Coverage" heading."""
    return ["##" + line if line.startswith("#") else line for line in markdown.splitlines()]


def judge_minimum(counts: LineCounts, minimum: int) -> Verdict:
    """Compares the covered share of the changed lines with a minimum in whole percent."""
    if counts.executable == 0:
        return Verdict(
            ":white_check_mark: No counted changed lines to check against the minimum"
            f" of {minimum}%.",
            is_below=False,
        )
    # Integer arithmetic, so that exactly 80% meets a minimum of 80.
    if (counts.executable - counts.uncovered) * 100 < minimum * counts.executable:
        return Verdict(f":x: Below the minimum of {minimum}% for the changed lines.", is_below=True)
    return Verdict(
        f":white_check_mark: Meets the minimum of {minimum}% for the changed lines.",
        is_below=False,
    )


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
