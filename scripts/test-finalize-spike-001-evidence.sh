#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
script="$repo_root/scripts/finalize-spike-001-evidence.sh"
test_root="$(mktemp -d)"
trap 'rm -rf "$test_root"' EXIT
fake_bin="$test_root/bin"
evidence_dir="$test_root/evidence"
invocation_log="$test_root/checker.log"
mkdir -p "$fake_bin" "$evidence_dir"
# macOS exposes some temporary directories through a /private symlink. Match
# the finalizer's physical canonicalization before comparing exact paths.
evidence_dir="$(cd "$evidence_dir" && pwd -P)"

fail() {
    echo "SPIKE-001 finalizer tests FAILED: $1" >&2
    exit 1
}

for name in spike-001-signed-build caps-lock-built-in caps-lock-external \
    right-option-built-in right-option-external; do
    printf '{}\n' >"$evidence_dir/$name.json"
done

cat >"$fake_bin/swift" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "build -c release --product wheel-evidence-check" ]]; then
    exit 0
fi
if [[ "$*" == "build -c release --show-bin-path" ]]; then
    printf '%s\n' "$WHEEL_FINALIZER_TEST_BIN"
    exit 0
fi
exit 64
EOF

cat >"$fake_bin/wheel-evidence-check" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$WHEEL_FINALIZER_TEST_LOG"
if [[ -n "${WHEEL_FINALIZER_TEST_MUTATE_EVIDENCE:-}" ]]; then
    printf '%s\n' '{"changed":true}' >>"$WHEEL_FINALIZER_TEST_MUTATE_EVIDENCE"
fi
if [[ -n "${WHEEL_FINALIZER_TEST_REPLACE_WITH_SYMLINK:-}" ]]; then
    target="$WHEEL_FINALIZER_TEST_REPLACE_WITH_SYMLINK"
    replacement="$WHEEL_FINALIZER_TEST_SYMLINK_SOURCE"
    rm -f -- "$target"
    ln -s "$replacement" "$target"
fi
exit "${WHEEL_FINALIZER_TEST_EXIT:-0}"
EOF
chmod +x "$fake_bin/swift" "$fake_bin/wheel-evidence-check"

confirmations=(
    --confirm-100-attempts-per-run
    --confirm-all-scenarios
    --confirm-all-reviews
    --confirm-clean-account
)

PATH="$fake_bin:$PATH" \
    WHEEL_FINALIZER_TEST_BIN="$fake_bin" \
    WHEEL_FINALIZER_TEST_LOG="$invocation_log" \
    bash "$script" "$evidence_dir" 120 go "${confirmations[@]}"

[[ "$(grep -c -- '^--attempt-count$' "$invocation_log")" -eq 4 ]] \
    || fail "canonical attempt attestations changed"
[[ "$(grep -c -- '^--attest-run-scenario$' "$invocation_log")" -eq 24 ]] \
    || fail "canonical scenario matrix changed"
[[ "$(grep -c -- '^--attest-run-review$' "$invocation_log")" -eq 16 ]] \
    || fail "canonical review matrix changed"
grep -Fxq -- "--profile" "$invocation_log" \
    || fail "final profile is missing"
grep -Fxq -- "spike-001-final" "$invocation_log" \
    || fail "final profile value changed"
grep -Fxq -- "clean-account" "$invocation_log" \
    || fail "clean-account attestation is missing"
grep -Fxq -- "120" "$invocation_log" \
    || fail "recording duration was not forwarded"
grep -Fxq -- "go" "$invocation_log" \
    || fail "operator decision was not forwarded"
for name in spike-001-signed-build caps-lock-built-in caps-lock-external \
    right-option-built-in right-option-external; do
    grep -Fxq -- "$evidence_dir/$name.json" "$invocation_log" \
        || fail "canonical evidence file is missing"
done

set +e
PATH="$fake_bin:$PATH" \
    WHEEL_FINALIZER_TEST_BIN="$fake_bin" \
    WHEEL_FINALIZER_TEST_LOG="$invocation_log" \
    WHEEL_FINALIZER_TEST_EXIT=2 \
    bash "$script" "$evidence_dir" 120 adjust "${confirmations[@]}" \
    >/dev/null 2>&1
checker_exit=$?
set -e
[[ "$checker_exit" -eq 2 ]] || fail "checker decision status was not preserved"

mutation_output=""
if mutation_output="$(
    PATH="$fake_bin:$PATH" \
        WHEEL_FINALIZER_TEST_BIN="$fake_bin" \
        WHEEL_FINALIZER_TEST_LOG="$invocation_log" \
        WHEEL_FINALIZER_TEST_MUTATE_EVIDENCE="$evidence_dir/caps-lock-built-in.json" \
        bash "$script" "$evidence_dir" 120 go "${confirmations[@]}" 2>&1
)"; then
    fail "evidence mutation during final assessment was accepted"
fi
[[ "$mutation_output" == *"evidence changed during final assessment"* ]] \
    || fail "evidence mutation emitted an unexpected diagnostic"
printf '%s\n' '{}' >"$evidence_dir/caps-lock-built-in.json"

symlink_source="$test_root/same-content.json"
printf '%s\n' '{}' >"$symlink_source"
symlink_output=""
if symlink_output="$(
    PATH="$fake_bin:$PATH" \
        WHEEL_FINALIZER_TEST_BIN="$fake_bin" \
        WHEEL_FINALIZER_TEST_LOG="$invocation_log" \
        WHEEL_FINALIZER_TEST_REPLACE_WITH_SYMLINK="$evidence_dir/caps-lock-built-in.json" \
        WHEEL_FINALIZER_TEST_SYMLINK_SOURCE="$symlink_source" \
        bash "$script" "$evidence_dir" 120 go "${confirmations[@]}" 2>&1
)"; then
    fail "same-content symlink replacement was accepted"
fi
[[ "$symlink_output" == *"evidence file type changed during final assessment"* ]] \
    || fail "symlink replacement emitted an unexpected diagnostic"
rm -f -- "$evidence_dir/caps-lock-built-in.json"
printf '%s\n' '{}' >"$evidence_dir/caps-lock-built-in.json"

if PATH="$fake_bin:$PATH" bash "$script" "$evidence_dir" 120 maybe \
    "${confirmations[@]}" >/dev/null 2>&1; then
    fail "unsupported decision was accepted"
fi
if PATH="$fake_bin:$PATH" bash "$script" "$evidence_dir" 120 \
    DECISION_AFTER_REVIEW "${confirmations[@]}" >/dev/null 2>&1; then
    fail "unreplaced decision placeholder was accepted"
fi
if PATH="$fake_bin:$PATH" bash "$script" "$evidence_dir" \
    RECORDING_SECONDS_AFTER_REVIEW go "${confirmations[@]}" >/dev/null 2>&1; then
    fail "unreplaced recording-duration placeholder was accepted"
fi

: >"$invocation_log"
if PATH="$fake_bin:$PATH" \
    WHEEL_FINALIZER_TEST_BIN="$fake_bin" \
    WHEEL_FINALIZER_TEST_LOG="$invocation_log" \
    bash "$script" "$evidence_dir" 120 go \
    --confirm-100-attempts-per-run \
    --confirm-all-scenarios \
    --confirm-all-reviews >/dev/null 2>&1; then
    fail "missing clean-account confirmation was accepted"
fi
[[ ! -s "$invocation_log" ]] \
    || fail "checker ran without all physical confirmations"

rm "$evidence_dir/right-option-external.json"
if PATH="$fake_bin:$PATH" bash "$script" "$evidence_dir" 120 go \
    "${confirmations[@]}" >/dev/null 2>&1; then
    fail "incomplete evidence matrix was accepted"
fi

echo "SPIKE-001 finalizer tests PASS"
