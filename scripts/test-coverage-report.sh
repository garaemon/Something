#!/bin/bash
set -euo pipefail

# Tests scripts/coverage-report.sh without a result bundle: the percent
# format, the verdict on the minimum, the usage errors, the LCOV conversion,
# the totals and the file table, and the changed lines that diff-cover reads
# from a throwaway Git repository and a hand-written LCOV.
# Run it with `mise run test-coverage-report`: a mise shim cannot resolve
# diff-cover inside the throwaway repository, which has no mise.toml.

script_directory=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
readonly script_directory
readonly coverage_report="$script_directory/coverage-report.sh"
# shellcheck source=scripts/coverage-report.sh
source "$coverage_report"

failure_count=0
test_directory=$(mktemp -d)
readonly test_directory
trap 'rm -rf "$test_directory"' EXIT

# The GIT_ variables that a Git hook sets, such as GIT_DIR, would point git at
# the real repository instead of the throwaway one.
while IFS= read -r variable; do
  unset "$variable"
done < <(compgen -e | grep '^GIT_' || true)

expect_equal() {
  local name=$1 expected=$2 actual=$3
  if [[ "$expected" == "$actual" ]]; then
    echo "ok: $name"
  else
    echo "FAIL: $name" >&2
    echo "  expected: $expected" >&2
    echo "  actual:   $actual" >&2
    failure_count=$((failure_count + 1))
  fi
}

test_should_round_share_half_up_to_one_decimal_place() {
  local actual
  actual=$(jq -r "$jq_percent"'.[] | percent' <<<'[0, 0.09, 0.83959322033898309, 0.12345, 0.1236, 0.0125, 1]' \
    | tr '\n' ' ')
  expect_equal "${FUNCNAME[0]}" "0.0% 9.0% 84.0% 12.3% 12.4% 1.3% 100.0% " "$actual"
}

# Prints the last line of the verdict and its status for a diff-cover JSON report.
judge_minimum() {
  local executable_lines=$1 uncovered_lines=$2 minimum_percent=$3
  local json_file="$test_directory/verdict.json"
  printf '{"total_num_lines": %s, "total_num_violations": %s}\n' \
    "$executable_lines" "$uncovered_lines" >"$json_file"
  local verdict status=0
  verdict=$(print_verdict "$json_file" "$minimum_percent") || status=$?
  echo "$(tail -1 <<<"$verdict") status=$status"
}

test_should_meet_minimum_at_exact_share() {
  expect_equal "${FUNCNAME[0]}" \
    ":white_check_mark: Meets the minimum of 80% for the changed lines. status=0" \
    "$(judge_minimum 5 1 80)"
}

test_should_fall_below_minimum_just_under_share() {
  expect_equal "${FUNCNAME[0]}" \
    ":x: Below the minimum of 80% for the changed lines. status=1" \
    "$(judge_minimum 5000 1001 80)"
}

test_should_fail_without_line_counts() {
  local json_file="$test_directory/broken.json"
  echo '{}' >"$json_file"
  local status=0
  # A subshell, because print_verdict exits instead of returning.
  (print_verdict "$json_file" 80 >/dev/null 2>&1) || status=$?
  expect_equal "${FUNCNAME[0]}" 1 "$status"
}

test_should_pass_without_counted_lines() {
  expect_equal "${FUNCNAME[0]}" \
    ":white_check_mark: No counted changed lines to check against the minimum of 80%. status=0" \
    "$(judge_minimum 0 0 80)"
}

# Stands in for xcrun in the sourced functions, so that they read the xccov
# JSON of `--report` from report_output_file and of `--archive` from
# xccov_output_file instead of a result bundle.
xcrun() {
  if [[ " $* " == *" --report "* ]]; then
    cat "$report_output_file"
  else
    cat "$xccov_output_file"
  fi
}

test_should_convert_executable_lines_to_lcov_relative_to_root() {
  xccov_output_file="$test_directory/archive.json"
  printf '%s\n' '{"/repo/Something/A.swift": [' \
    '{"line": 1, "isExecutable": false},' \
    '{"line": 2, "isExecutable": true, "executionCount": 3},' \
    '{"line": 3, "isExecutable": true, "executionCount": 0}]}' >"$xccov_output_file"
  write_lcov unused.xcresult /repo "$test_directory/converted.lcov"
  expect_equal "${FUNCNAME[0]}" "SF:Something/A.swift DA:2,3 DA:3,0 end_of_record " \
    "$(tr '\n' ' ' <"$test_directory/converted.lcov")"
}

readonly sample_report_json='{"targets": [{"name": "Something.app", "lineCoverage": 0.75,
  "coveredLines": 6, "executableLines": 8, "files": [
  {"name": "B.swift", "lineCoverage": 1, "coveredLines": 4, "executableLines": 4},
  {"name": "C.swift", "lineCoverage": 0.5, "coveredLines": 1, "executableLines": 2},
  {"name": "A.swift", "lineCoverage": 0.5, "coveredLines": 1, "executableLines": 2}]}]}'

test_should_print_target_totals() {
  expect_equal "${FUNCNAME[0]}" "**Something.app**: 75.0% (6 / 8 lines)" \
    "$(print_target_totals "$sample_report_json")"
}

test_should_list_files_least_covered_first() {
  expect_equal "${FUNCNAME[0]}" \
    "| A.swift | 50.0% | 1 / 2 | | C.swift | 50.0% | 1 / 2 | | B.swift | 100.0% | 4 / 4 |" \
    "$(print_file_table "$sample_report_json" | grep '\.swift' | tr '\n' ' ' | sed 's/ $//')"
}

run_with_status() {
  local status=0
  "$@" >/dev/null 2>&1 || status=$?
  echo "$status"
}

test_should_reject_usage_errors() {
  expect_equal "${FUNCNAME[0]}: no arguments" 2 "$(run_with_status "$coverage_report")"
  expect_equal "${FUNCNAME[0]}: four arguments" 2 \
    "$(run_with_status "$coverage_report" a b 80 d)"
  expect_equal "${FUNCNAME[0]}: minimum over 100" 2 \
    "$(run_with_status "$coverage_report" a origin/main 101)"
  expect_equal "${FUNCNAME[0]}: minimum with leading zero" 2 \
    "$(run_with_status "$coverage_report" a origin/main 080)"
  expect_equal "${FUNCNAME[0]}: minimum without base ref" 2 \
    "$(run_with_status "$coverage_report" a '' 80)"
}

run_git() {
  # Skips the hooks of the user's global configuration, which could fail the commit.
  git -C "$repository" -c core.hooksPath=/dev/null "$@"
}

# Builds a repository where the working tree adds one line to each of three
# files, and an LCOV that covers the line in A.swift only.
make_repository() {
  repository=$(mktemp -d "$test_directory/repository.XXXXXX")
  mkdir -p "$repository/Something/Sub"
  run_git init --quiet
  run_git config user.name Test
  run_git config user.email test@example.com
  run_git config commit.gpgsign false
  local path
  for path in Something/A.swift Something/Sub/B.swift Something/C+Live.swift; do
    echo first >"$repository/$path"
  done
  printf '%s\r\n' '# Sources that drive the real system.' '' '  Something/*+Live.swift  ' \
    >"$repository/.coverage-ignore"
  run_git add --all
  run_git commit --quiet --message Commit
  for path in Something/A.swift Something/Sub/B.swift Something/C+Live.swift; do
    echo second >>"$repository/$path"
  done
  printf '%s\n' \
    SF:Something/A.swift DA:2,1 end_of_record \
    SF:Something/Sub/B.swift DA:2,0 end_of_record \
    SF:Something/C+Live.swift DA:2,0 end_of_record >"$test_directory/coverage.lcov"
}

test_should_count_nested_files_without_ignored_ones_from_any_directory() {
  make_repository
  local json_file="$test_directory/changed.json"
  (cd "$repository/Something/Sub" \
    && print_changed_lines "$test_directory/coverage.lcov" HEAD "$repository" "$json_file" \
      >/dev/null)
  expect_equal "${FUNCNAME[0]}: files" "Something/A.swift Something/Sub/B.swift" \
    "$(jq -r '.src_stats | keys | join(" ")' "$json_file")"
  expect_equal "${FUNCNAME[0]}: uncovered lines" 1 "$(jq '.total_num_violations' "$json_file")"
}

# Runs the whole script on the repository of make_repository, where the
# working tree changes one covered and one uncovered line that count.
run_report_on_repository() {
  local minimum_percent=$1
  local root
  root=$(git -C "$repository" rev-parse --show-toplevel)
  report_output_file="$test_directory/report.json"
  echo "$sample_report_json" >"$report_output_file"
  xccov_output_file="$test_directory/repository-archive.json"
  jq -n --arg root "$root" '{
    ($root + "/Something/A.swift"): [{"line": 2, "isExecutable": true, "executionCount": 1}],
    ($root + "/Something/Sub/B.swift"): [{"line": 2, "isExecutable": true, "executionCount": 0}],
    ($root + "/Something/C+Live.swift"): [{"line": 2, "isExecutable": true, "executionCount": 0}]
  }' >"$xccov_output_file"
  (cd "$repository" && main unused.xcresult HEAD "$minimum_percent" >/dev/null)
}

test_should_exit_with_3_below_minimum() {
  make_repository
  expect_equal "${FUNCNAME[0]}" 3 "$(run_with_status run_report_on_repository 51)"
}

test_should_succeed_at_minimum() {
  make_repository
  expect_equal "${FUNCNAME[0]}" 0 "$(run_with_status run_report_on_repository 50)"
}

test_should_round_share_half_up_to_one_decimal_place
test_should_meet_minimum_at_exact_share
test_should_fall_below_minimum_just_under_share
test_should_pass_without_counted_lines
test_should_fail_without_line_counts
test_should_reject_usage_errors
test_should_convert_executable_lines_to_lcov_relative_to_root
test_should_print_target_totals
test_should_list_files_least_covered_first
test_should_count_nested_files_without_ignored_ones_from_any_directory
test_should_exit_with_3_below_minimum
test_should_succeed_at_minimum

if [[ "$failure_count" -gt 0 ]]; then
  echo "$failure_count failed" >&2
  exit 1
fi
echo "all passed"
