#!/bin/bash
set -euo pipefail

# Prints the line coverage of an Xcode result bundle as Markdown: the total of
# each target, then the coverage of the lines changed since [base ref] when the
# argument is given, then a collapsible table of files, least covered first.
# With [minimum percent], an integer from 0 to 100 that needs [base ref], the
# script prints the whole report and then exits with status 3 when the changed
# lines fall below it. A minimum without a base ref exits with status 2.
# Usage: coverage-report.sh <path to .xcresult> [base ref] [minimum percent]

if [[ $# -lt 1 || $# -gt 3 ]]; then
  echo "usage: $0 <path to .xcresult> [base ref] [minimum percent]" >&2
  exit 2
fi
result_bundle_path="$1"
base_ref="${2:-}"
minimum_percent="${3:-}"
readonly below_minimum_status=3
diff_report_status=0
if [[ -n "$minimum_percent" && ! "$minimum_percent" =~ ^(100|[1-9]?[0-9])$ ]]; then
  echo "error: the minimum percent must be an integer from 0 to 100: $minimum_percent" >&2
  exit 2
fi
if [[ -n "$minimum_percent" && -z "$base_ref" ]]; then
  echo "error: the minimum percent needs a base ref to measure the changed lines" >&2
  exit 2
fi
script_directory=$(cd "$(dirname "$0")" && pwd)

coverage_json=$(xcrun xccov view --report --json "$result_bundle_path")
# Keeps one decimal place, such as "9.0%", so that the right-aligned column of
# percentages lines up.
jq_percent_definition='def percent: . * 1000 | round | "\(. / 10 | floor).\(. % 10)%";'

echo "## Unit Test Coverage"
echo
jq -r "$jq_percent_definition"'
  .targets[]
  | "**\(.name)**: \(.lineCoverage | percent) (\(.coveredLines) / \(.executableLines) lines)"
' <<<"$coverage_json"
if [[ -n "$base_ref" ]]; then
  echo
  "$script_directory/diff-coverage-report.sh" "$result_bundle_path" "$base_ref" \
    "$minimum_percent" || diff_report_status=$?
  if [[ "$diff_report_status" -ne 0 && "$diff_report_status" -ne "$below_minimum_status" ]]; then
    exit "$diff_report_status"
  fi
fi
echo
echo "<details>"
echo "<summary>Coverage by file</summary>"
echo
echo "| File | Coverage | Covered lines |"
echo "| --- | ---: | ---: |"
jq -r "$jq_percent_definition"'
  [.targets[].files[]]
  | sort_by(.lineCoverage, .name)[]
  | "| \(.name) | \(.lineCoverage | percent) | \(.coveredLines) / \(.executableLines) |"
' <<<"$coverage_json"
echo
echo "</details>"
exit "$diff_report_status"
