"""Tests coverage_report.py without a result bundle.

Run them with `mise run test-coverage-report`, which puts diff-cover on PATH.
"""

import contextlib
import io
import json
import os
import subprocess
import tempfile
import unittest
from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path
from unittest import mock

import coverage_report
from coverage_report import (
    ChangedLines,
    ExitStatus,
    GatedChangedLines,
    LineCounts,
    TotalsOnly,
    UsageError,
    convert_to_lcov,
    format_percent,
    judge_minimum,
    measure_changed_lines,
    parse_coverage_summary,
    parse_options,
    read_ignore_globs,
    read_line_counts,
    render_file_table,
    render_target_totals,
)

SAMPLE_REPORT_JSON = json.dumps(
    {
        "targets": [
            {
                "name": "Something.app",
                "lineCoverage": 0.75,
                "coveredLines": 6,
                "executableLines": 8,
                "files": [
                    {
                        "name": "B.swift",
                        "lineCoverage": 1,
                        "coveredLines": 4,
                        "executableLines": 4,
                    },
                    {
                        "name": "C.swift",
                        "lineCoverage": 0.5,
                        "coveredLines": 1,
                        "executableLines": 2,
                    },
                    {
                        "name": "A.swift",
                        "lineCoverage": 0.5,
                        "coveredLines": 1,
                        "executableLines": 2,
                    },
                ],
            }
        ]
    }
)
CHANGED_PATHS = ("Something/A.swift", "Something/Sub/B.swift", "Something/C+Live.swift")
# The Git hook variables, such as GIT_DIR, would point git at the real repository.
ISOLATED_ENVIRONMENT = {
    name: value for name, value in os.environ.items() if not name.startswith("GIT_")
}


class ReportTableTest(unittest.TestCase):
    def test_should_round_half_up_to_one_decimal_place(self) -> None:
        # 1001 / 2000 is 0.5005, which a float holds just below the half.
        cases = {(0, 1): "0.0%", (9, 100): "9.0%", (1001, 2000): "50.1%",
                 (12345, 100000): "12.3%", (1236, 10000): "12.4%", (125, 10000): "1.3%",
                 (1, 1): "100.0%", (0, 0): "0.0%"}  # fmt: skip
        for (covered, executable), expected in cases.items():
            with self.subTest(covered=covered, executable=executable):
                self.assertEqual(format_percent(covered, executable), expected)

    def test_should_print_target_totals(self) -> None:
        summary = parse_coverage_summary(SAMPLE_REPORT_JSON)

        self.assertEqual(render_target_totals(summary), ["**Something.app**: 75.0% (6 / 8 lines)"])

    def test_should_list_files_least_covered_first(self) -> None:
        summary = parse_coverage_summary(SAMPLE_REPORT_JSON)

        rows = [line for line in render_file_table(summary) if ".swift" in line]

        self.assertEqual(
            rows,
            [
                "| A.swift | 50.0% | 1 / 2 |",
                "| C.swift | 50.0% | 1 / 2 |",
                "| B.swift | 100.0% | 4 / 4 |",
            ],
        )


class LcovTest(unittest.TestCase):
    def test_should_convert_executable_lines_to_lcov_relative_to_root(self) -> None:
        archive_json = json.dumps(
            {
                "/repo/Something/A.swift": [
                    {"line": 1, "isExecutable": False},
                    {"line": 2, "isExecutable": True, "executionCount": 3},
                    {"line": 3, "isExecutable": True, "executionCount": 0},
                ]
            }
        )

        lcov = convert_to_lcov(archive_json, Path("/repo"))

        self.assertEqual(lcov, "SF:Something/A.swift\nDA:2,3\nDA:3,0\nend_of_record\n")


class MinimumTest(unittest.TestCase):
    def test_should_meet_minimum_at_exact_share(self) -> None:
        verdict = judge_minimum(LineCounts(executable=5, uncovered=1), 80)

        self.assertEqual(
            (verdict.is_below, verdict.message),
            (
                False,
                ":white_check_mark: Meets the minimum of 80% for the changed lines.",
            ),
        )

    def test_should_fall_below_minimum_just_under_share(self) -> None:
        verdict = judge_minimum(LineCounts(executable=5000, uncovered=1001), 80)

        self.assertEqual(
            (verdict.is_below, verdict.message),
            (True, ":x: Below the minimum of 80% for the changed lines."),
        )

    def test_should_pass_without_counted_lines(self) -> None:
        verdict = judge_minimum(LineCounts(executable=0, uncovered=0), 80)

        self.assertEqual(
            (verdict.is_below, verdict.message),
            (
                False,
                ":white_check_mark: No counted changed lines to check against the minimum of 80%.",
            ),
        )


class JsonInputTest(unittest.TestCase):
    def test_should_reject_xccov_report_with_text_count(self) -> None:
        report = json.loads(SAMPLE_REPORT_JSON)
        report["targets"][0]["coveredLines"] = "6"

        with self.assertRaises(ValueError):
            parse_coverage_summary(json.dumps(report))

    def test_should_reject_xccov_line_with_text_number(self) -> None:
        archive_json = json.dumps({"/repo/A.swift": [{"line": "2", "isExecutable": True}]})

        with self.assertRaises(ValueError):
            convert_to_lcov(archive_json, Path("/repo"))

    def test_should_reject_diff_cover_report_without_counts(self) -> None:
        with self.assertRaises(ValueError):
            read_line_counts("{}")


class OptionsTest(unittest.TestCase):
    def test_should_report_totals_only_without_base_ref(self) -> None:
        options = parse_options(["build/Test.xcresult", "", ""], Path("/work"))

        self.assertEqual(
            (options.result_bundle, options.request),
            (Path("/work/build/Test.xcresult"), TotalsOnly()),
        )

    def test_should_measure_changed_lines_against_minimum(self) -> None:
        options = parse_options(["build/Test.xcresult", "origin/main", "80"], Path("/work"))

        self.assertEqual(options.request, GatedChangedLines(base_ref="origin/main", minimum=80))

    def test_should_measure_changed_lines_without_minimum(self) -> None:
        options = parse_options(["build/Test.xcresult", "origin/main", ""], Path("/work"))

        self.assertEqual(options.request, ChangedLines(base_ref="origin/main"))

    def test_should_reject_usage_errors(self) -> None:
        cases = {
            "no arguments": [],
            "four arguments": ["a", "b", "80", "d"],
            "minimum over 100": ["a", "origin/main", "101"],
            "minimum with leading zero": ["a", "origin/main", "080"],
            "minimum that is not ASCII": ["a", "origin/main", "٨٠"],
            "minimum without base ref": ["a", "", "80"],
        }
        for name, arguments in cases.items():
            with self.subTest(name), self.assertRaises(UsageError):
                parse_options(arguments, Path("/work"))


class IgnoreGlobsTest(unittest.TestCase):
    def test_should_read_globs_without_comments_blanks_and_spaces(self) -> None:
        text = "# Sources that drive the real system.\r\n\r\n  Something/*+Live.swift  \r\n"

        self.assertEqual(read_ignore_globs(text), ["Something/*+Live.swift"])


@dataclass(frozen=True)
class MainResult:
    status: int
    lines: list[str]


class RepositoryTest(unittest.TestCase):
    """Runs the script on a repository whose working tree adds one line to three files.

    A stand-in for xccov covers the line in A.swift only, and .coverage-ignore skips
    C+Live.swift. The tests run main end to end, and diff-cover whenever a base ref is
    given.
    """

    def setUp(self) -> None:
        temporary_directory = tempfile.TemporaryDirectory()
        self.addCleanup(temporary_directory.cleanup)
        # git reports the resolved path, such as /private/var for /var on macOS.
        self.repository = Path(temporary_directory.name).resolve()
        (self.repository / "Something/Sub").mkdir(parents=True)
        self.run_git("init", "--quiet")
        self.run_git("config", "user.name", "Test")
        self.run_git("config", "user.email", "test@example.com")
        self.run_git("config", "commit.gpgsign", "false")
        for path in CHANGED_PATHS:
            (self.repository / path).write_text("first\n")
        (self.repository / ".coverage-ignore").write_text("# Comment.\n\nSomething/*+Live.swift\n")
        self.run_git("add", "--all")
        self.run_git("commit", "--quiet", "--message", "Commit")
        for path in CHANGED_PATHS:
            (self.repository / path).write_text("first\nsecond\n")
        environment_patch = mock.patch.dict(os.environ, ISOLATED_ENVIRONMENT, clear=True)
        environment_patch.start()
        self.addCleanup(environment_patch.stop)

    def run_git(self, *arguments: str) -> None:
        # Skips the hooks of the user's global configuration, which could fail the commit.
        subprocess.run(
            ["git", "-c", "core.hooksPath=/dev/null", *arguments],
            cwd=self.repository,
            env=ISOLATED_ENVIRONMENT,
            check=True,
        )

    def make_archive_json(self) -> str:
        execution_counts = {
            "Something/A.swift": 1,
            "Something/Sub/B.swift": 0,
            "Something/C+Live.swift": 0,
        }
        return json.dumps(
            {
                str(self.repository / path): [
                    {"line": 2, "isExecutable": True, "executionCount": count}
                ]
                for path, count in execution_counts.items()
            }
        )

    def fake_xccov(self, arguments: Sequence[str]) -> str:
        return SAMPLE_REPORT_JSON if "--report" in arguments else self.make_archive_json()

    def run_main(self, *arguments: str) -> MainResult:
        output = io.StringIO()
        with (
            mock.patch.object(coverage_report, "run_xccov", self.fake_xccov),
            contextlib.chdir(self.repository),
            contextlib.redirect_stdout(output),
        ):
            status = coverage_report.main(["unused.xcresult", *arguments])
        return MainResult(status=status, lines=output.getvalue().splitlines())

    def test_should_count_nested_files_without_ignored_ones_from_any_directory(
        self,
    ) -> None:
        lcov = convert_to_lcov(self.make_archive_json(), self.repository)

        with contextlib.chdir(self.repository / "Something/Sub"):
            result = measure_changed_lines(lcov, "HEAD", self.repository)

        self.assertEqual(result.counts, LineCounts(executable=2, uncovered=1))

    def test_should_exit_with_3_below_minimum(self) -> None:
        self.assertEqual(self.run_main("HEAD", "51").status, ExitStatus.BELOW_MINIMUM)

    def test_should_succeed_at_minimum(self) -> None:
        self.assertEqual(self.run_main("HEAD", "50").status, ExitStatus.SUCCESS)

    def test_should_fail_when_diff_cover_fails(self) -> None:
        error_output = io.StringIO()
        with contextlib.redirect_stderr(error_output):
            status = self.run_main("no-such-ref", "80").status

        self.assertEqual(status, ExitStatus.FAILURE)

    def test_should_report_error_of_failed_command_in_its_own_output(self) -> None:
        error_output = io.StringIO()
        with contextlib.redirect_stderr(error_output):
            self.run_main("no-such-ref", "80")

        # The command line in the exception also names the ref, so the test counts a line
        # that only diff-cover writes.
        self.assertEqual(
            error_output.getvalue().count("Could not find the branch to compare to"), 1
        )

    def test_should_print_sections_in_order_with_verdict(self) -> None:
        lines = self.run_main("HEAD", "51").lines
        expected_order = [
            "## Unit Test Coverage",
            "**Something.app**: 75.0% (6 / 8 lines)",
            "### Diff Coverage",
            ":x: Below the minimum of 51% for the changed lines.",
            "<summary>Coverage by file</summary>",
        ]

        self.assertEqual([line for line in lines if line in expected_order], expected_order)

    def test_should_print_changed_lines_without_verdict_when_no_minimum(self) -> None:
        result = self.run_main("HEAD")

        self.assertEqual(
            (
                result.status,
                "### Diff Coverage" in result.lines,
                any("minimum" in line for line in result.lines),
            ),
            (ExitStatus.SUCCESS, True, False),
        )

    def test_should_print_only_totals_and_files_without_base_ref(self) -> None:
        summary = parse_coverage_summary(SAMPLE_REPORT_JSON)
        expected = [
            "## Unit Test Coverage",
            "",
            *render_target_totals(summary),
            "",
            *render_file_table(summary),
        ]

        self.assertEqual(self.run_main().lines, expected)


if __name__ == "__main__":
    unittest.main()
