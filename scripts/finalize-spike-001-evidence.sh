#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

fail() {
    echo "SPIKE-001 final evidence FAILED: $1" >&2
    exit 1
}

[[ $# -eq 7 ]] \
    || fail "physical attestation confirmations are required"

evidence_dir="$1"
recording_seconds="$2"
decision="$3"
[[ "$4" == "--confirm-100-attempts-per-run" ]] \
    || fail "100-attempt confirmation is required"
[[ "$5" == "--confirm-all-scenarios" ]] \
    || fail "scenario confirmation is required"
[[ "$6" == "--confirm-all-reviews" ]] \
    || fail "manual review confirmation is required"
[[ "$7" == "--confirm-clean-account" ]] \
    || fail "clean-account confirmation is required"

[[ -d "$evidence_dir" ]] || fail "evidence directory is unavailable"
evidence_dir="$(cd "$evidence_dir" && pwd -P)" \
    || fail "evidence directory is unavailable"
[[ "$recording_seconds" =~ ^[0-9]+$ ]] \
    || fail "recording duration must be a whole number of seconds"
case "$decision" in
    go|adjust|stop) ;;
    *) fail "decision must be go, adjust, or stop" ;;
esac

run_labels=(caps-lock-built-in caps-lock-external right-option-built-in right-option-external)
evidence_files=()
for run_label in "${run_labels[@]}"; do
    evidence_file="$evidence_dir/$run_label.json"
    [[ -s "$evidence_file" && ! -L "$evidence_file" ]] \
        || fail "a canonical physical run is missing or invalid"
    evidence_files+=("$evidence_file")
done
signed_build_evidence="$evidence_dir/spike-001-signed-build.json"
[[ -s "$signed_build_evidence" && ! -L "$signed_build_evidence" ]] \
    || fail "signed-build evidence is missing or invalid"

command -v shasum >/dev/null 2>&1 \
    || fail "evidence integrity check is unavailable"
evidence_digest() {
    shasum -a 256 -- "$signed_build_evidence" "${evidence_files[@]}" \
        2>/dev/null
}
initial_evidence_digest="$(evidence_digest)" \
    || fail "evidence integrity snapshot failed"

# Suppress compiler diagnostics because this command's output is commonly
# attached to review evidence and local checkout paths are not shareable.
cd "$repo_root"
swift build -c release --product wheel-evidence-check >/dev/null 2>&1 \
    || fail "evidence checker build failed"
bin_path="$(swift build -c release --show-bin-path 2>/dev/null)" \
    || fail "evidence checker location is unavailable"
checker="$bin_path/wheel-evidence-check"
[[ -x "$checker" ]] || fail "evidence checker is unavailable"

scenarios=(finder chrome vscode full-screen sleep-wake timeout-recovery)
reviews=(event-order intended-vs-observed stuck-state side-effects)
scenario_args=()
review_args=()
attempt_args=()
for run_label in "${run_labels[@]}"; do
    attempt_args+=(--attempt-count "$run_label" 100)
    for scenario in "${scenarios[@]}"; do
        scenario_args+=(--attest-run-scenario "$run_label" "$scenario")
    done
    for review in "${reviews[@]}"; do
        review_args+=(--attest-run-review "$run_label" "$review")
    done
done

set +e
"$checker" \
    --profile spike-001-final \
    "${attempt_args[@]}" \
    "${scenario_args[@]}" \
    "${review_args[@]}" \
    --attest-environment clean-account \
    --signed-build-evidence "$signed_build_evidence" \
    --recording-duration-seconds "$recording_seconds" \
    --record-decision "$decision" \
    "${evidence_files[@]}"
checker_status=$?
set -e

final_evidence_digest="$(evidence_digest)" \
    || fail "evidence integrity recheck failed"
[[ "$initial_evidence_digest" == "$final_evidence_digest" ]] \
    || fail "evidence changed during final assessment"
for evidence_file in "$signed_build_evidence" "${evidence_files[@]}"; do
    [[ -s "$evidence_file" && ! -L "$evidence_file" ]] \
        || fail "evidence file type changed during final assessment"
done
exit "$checker_status"
