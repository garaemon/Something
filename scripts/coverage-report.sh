#!/bin/bash
set -euo pipefail

# Prints the line coverage of an Xcode result bundle as Markdown.
#
# Usage: coverage-report.sh <path to .xcresult> [base ref] [minimum percent]
#
# The report lists the total of each target and a table of files. With a base
# ref, diff-cover adds the coverage of the lines under Something/ changed since
# the merge base with that ref, skipping the globs of .coverage-ignore. With a
# minimum too, the script exits with status 3 when those lines fall below it.
# An empty base ref or minimum counts as absent.

readonly usage_status=2
readonly below_minimum_status=3
readonly usage="usage: coverage-report.sh <path to .xcresult> [base ref] [minimum percent]"

# Formats a share from 0 to 1 as a percent with one decimal place, rounded half
# up, such as 9.0%, so that a right-aligned column of percentages lines up.
# shellcheck disable=SC2016 # $permille is a jq variable, not a shell one.
readonly jq_percent='def percent: (. * 1000 + 0.5 | floor) as $permille
  | "\($permille / 10 | floor).\($permille % 10)%";'

fail_usage() {
  echo "$1" >&2
  exit "$usage_status"
}

print_target_totals() {
  local report_json=$1
  jq -r "$jq_percent"'.targets[]
    | "**\(.name)**: \(.lineCoverage | percent) (\(.coveredLines) / \(.executableLines) lines)"' \
    <<<"$report_json"
}

print_file_table() {
  local report_json=$1
  printf '%s\n' "<details>" "<summary>Coverage by file</summary>" "" \
    "| File | Coverage | Covered lines |" "| --- | ---: | ---: |"
  jq -r "$jq_percent"'[.targets[].files[]] | sort_by(.lineCoverage, .name)[]
    | "| \(.name) | \(.lineCoverage | percent) | \(.coveredLines) / \(.executableLines) |"' \
    <<<"$report_json"
  printf '%s\n' "" "</details>"
}

# Writes the line coverage of the result bundle as LCOV, the input of
# diff-cover, with paths relative to the repository root as git names them.
write_lcov() {
  local result_bundle=$1 repository_root=$2 lcov_file=$3
  xcrun xccov view --archive --json "$result_bundle" \
    | jq -r --arg root "$repository_root/" 'to_entries[]
      | "SF:\(.key | ltrimstr($root))",
        (.value[] | select(.isExecutable) | "DA:\(.line),\(.executionCount)"),
        "end_of_record"' >"$lcov_file"
}

# Prints the diff-cover report of the changed lines with its headings moved
# below the "Unit Test Coverage" heading, and writes its JSON to json_file.
print_changed_lines() {
  local lcov_file=$1 base_ref=$2 repository_root=$3 json_file=$4
  local markdown_file="${json_file%.json}.md"
  local exclude_arguments=()
  if [[ -f "$repository_root/.coverage-ignore" ]]; then
    local glob
    while IFS= read -r glob; do
      exclude_arguments+=("$glob")
    done < <(sed -e 's/[[:space:]]*$//' -e 's/^[[:space:]]*//' -e '/^#/d' -e '/^$/d' \
      "$repository_root/.coverage-ignore")
  fi
  if [[ ${#exclude_arguments[@]} -gt 0 ]]; then
    exclude_arguments=(--exclude "${exclude_arguments[@]}")
  fi
  # diff-cover matches --exclude with fnmatch, whose * also matches /, as the
  # comment of .coverage-ignore promises. --include is a recursive glob instead,
  # resolved against the current directory, so it needs ** and the root.
  (cd "$repository_root" \
    && diff-cover "$lcov_file" --quiet --compare-branch="$base_ref" --include 'Something/**' \
      ${exclude_arguments[@]+"${exclude_arguments[@]}"} \
      --format "markdown:$markdown_file,json:$json_file")
  sed -e 's/^#/###/' "$markdown_file"
}

# Prints the verdict on the minimum, and returns 1 when the changed lines fall
# below it. Exits with 1 when the report holds no line counts.
print_verdict() {
  local json_file=$1 minimum_percent=$2
  local executable_lines uncovered_lines
  executable_lines=$(jq '.total_num_lines' "$json_file")
  uncovered_lines=$(jq '.total_num_violations' "$json_file")
  # The caller tests the status, which turns off set -e here, and bash reads an
  # empty or null count as 0, which would pass the minimum.
  if ! [[ "$executable_lines" =~ ^[0-9]+$ && "$uncovered_lines" =~ ^[0-9]+$ ]]; then
    echo "error: no line counts in the diff-cover report $json_file" >&2
    exit 1
  fi
  echo
  if [[ "$executable_lines" -eq 0 ]]; then
    echo ":white_check_mark: No counted changed lines to check against the minimum of ${minimum_percent}%."
    return 0
  fi
  # Integer arithmetic, so that exactly 80% meets a minimum of 80.
  if (((executable_lines - uncovered_lines) * 100 < minimum_percent * executable_lines)); then
    echo ":x: Below the minimum of ${minimum_percent}% for the changed lines."
    return 1
  fi
  echo ":white_check_mark: Meets the minimum of ${minimum_percent}% for the changed lines."
}

main() {
  if [[ $# -lt 1 || $# -gt 3 ]]; then
    fail_usage "$usage"
  fi
  local result_bundle=$1 base_ref=${2:-} minimum_percent=${3:-}
  if [[ -n "$minimum_percent" && ! "$minimum_percent" =~ ^(100|[1-9]?[0-9])$ ]]; then
    fail_usage "error: the minimum percent must be an integer from 0 to 100: $minimum_percent"
  fi
  if [[ -n "$minimum_percent" && -z "$base_ref" ]]; then
    fail_usage "error: the minimum percent needs a base ref to measure the changed lines"
  fi

  local repository_root report_json work_directory
  repository_root=$(git rev-parse --show-toplevel)
  report_json=$(xcrun xccov view --report --json "$result_bundle")
  work_directory=$(mktemp -d)
  # shellcheck disable=SC2064 # Expands now, because the local is gone at exit.
  trap "rm -rf '$work_directory'" EXIT

  local exit_status=0
  printf '%s\n' "## Unit Test Coverage" ""
  print_target_totals "$report_json"
  if [[ -n "$base_ref" ]]; then
    write_lcov "$result_bundle" "$repository_root" "$work_directory/coverage.lcov"
    echo
    print_changed_lines "$work_directory/coverage.lcov" "$base_ref" "$repository_root" \
      "$work_directory/diff-cover.json"
    if [[ -n "$minimum_percent" ]]; then
      print_verdict "$work_directory/diff-cover.json" "$minimum_percent" \
        || exit_status=$below_minimum_status
    fi
  fi
  echo
  print_file_table "$report_json"
  return "$exit_status"
}

# Runs only when executed, so that scripts/test-coverage-report.sh can source
# the functions.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
