#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
runbook="$repo_root/docs/SPIKE-001-FINAL-EVIDENCE.md"

fail() {
    echo "SPIKE-001 runbook contract FAILED: $1" >&2
    exit 1
}

required_text=(
    "fix/SPIKE-001-signed-capture-harness"
    "signed with the staged"
    "scripts/prepare-spike-001-physical.sh"
    "scripts/run-spike-001-slot.sh caps-lock-built-in"
    "scripts/run-spike-001-slot.sh caps-lock-external"
    "scripts/run-spike-001-slot.sh right-option-built-in"
    "scripts/run-spike-001-slot.sh right-option-external"
    "scripts/finalize-spike-001-evidence.sh .. RECORDING_SECONDS_AFTER_REVIEW DECISION_AFTER_REVIEW"
    "--confirm-100-attempts-per-run"
    "--confirm-all-scenarios"
    "--confirm-all-reviews"
    "--confirm-clean-account"
    "--profile spike-001-final"
    "--signed-build-evidence ../spike-001-signed-build.json"
    "--recording-duration-seconds RECORDING_SECONDS_AFTER_REVIEW"
    "--record-decision DECISION_AFTER_REVIEW"
    "--attempt-count caps-lock-built-in 100"
    "--attempt-count caps-lock-external 100"
    "--attempt-count right-option-built-in 100"
    "--attempt-count right-option-external 100"
    "../caps-lock-built-in.json"
    "../caps-lock-external.json"
    "../right-option-built-in.json"
    "../right-option-external.json"
)

for text in "${required_text[@]}"; do
    grep -Fq -- "$text" "$runbook" \
        || fail "canonical physical handoff is incomplete"
done

if grep -Fq -- "scripts/finalize-spike-001-evidence.sh .. 120 go" "$runbook"; then
    fail "runbook preselected a GO decision"
fi
if grep -Fq -- "scripts/finalize-spike-001-evidence.sh .. 120 DECISION_AFTER_REVIEW" "$runbook"; then
    fail "runbook preselected a recording duration"
fi

for stale_text in "spike/GH-1-global-input-capture" "/tmp/wheel-spike-001-final.json"; do
    if grep -Fq -- "$stale_text" "$runbook"; then
        fail "stale physical handoff returned"
    fi
done

echo "SPIKE-001 runbook contract PASS"
