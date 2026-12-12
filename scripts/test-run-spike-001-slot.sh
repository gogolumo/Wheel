#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
script="$repo_root/scripts/run-spike-001-slot.sh"
test_root="$(mktemp -d)"
test_root="$(cd "$test_root" && pwd -P)"
fake_bin="$test_root/bin"
invocation_log="$test_root/swift-invocation"
signed_build_evidence="$test_root/spike-001-signed-build.json"
capture_executable="$repo_root/dist/Wheel.app/Contents/MacOS/WheelInputSpike"
app="$repo_root/dist/Wheel.app"
slot_lock="$repo_root/dist/.spike-001-slot.lock"
acquisition_lock="$repo_root/dist/.spike-001-slot-acquire.lock"
signature_marker="$test_root/capture-complete"
app_launch_marker="$test_root/wheel-started"
[[ ! -e "$repo_root/dist/Wheel.app" ]] || {
    echo "SPIKE-001 physical slot tests FAILED: test requires no existing dist/Wheel.app" >&2
    exit 1
}
trap 'rm -rf "$test_root" "$repo_root/dist/Wheel.app" "$slot_lock" "$acquisition_lock"' EXIT
mkdir -p "$fake_bin" "$(dirname "$capture_executable")" \
    "$app/Contents/Resources/Wheel_WheelApp.bundle"
printf '%s\n' '{}' >"$signed_build_evidence"
: >"$app/Contents/Info.plist"
: >"$app/Contents/MacOS/Wheel"
: >"$app/Contents/Resources/Wheel.icns"
chmod +x "$app/Contents/MacOS/Wheel"
for resource in WheelSymbol.pdf WheelSymbolLight.pdf \
    WheelSymbolMonochromeBlack.pdf WheelSymbolMonochromeWhite.pdf \
    WheelMenuBarTemplate.pdf WheelAppIcon.png; do
    : >"$app/Contents/Resources/Wheel_WheelApp.bundle/$resource"
done

fail() {
    echo "SPIKE-001 physical slot tests FAILED: $1" >&2
    exit 1
}

cat >"$fake_bin/git" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    *"rev-parse --verify @{upstream}"*)
        printf '%s\n' "${WHEEL_SLOT_TEST_UPSTREAM:-0123456789012345678901234567890123456789}"
        ;;
    *"rev-parse --verify HEAD"*)
        printf '%s\n' "0123456789012345678901234567890123456789"
        ;;
    *"status --porcelain"*)
        [[ "${WHEEL_SLOT_TEST_DIRTY:-0}" == 0 ]] \
            || printf '%s\n' "?? private-account-filename"
        ;;
    *)
        exit 64
        ;;
esac
EOF

cat >"$fake_bin/uname" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' Darwin
EOF

cat >"$fake_bin/plutil" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    *CFBundleExecutable*) printf '%s\n' Wheel ;;
    *CFBundleIdentifier*) printf '%s\n' dev.gogolumo.Wheel ;;
    *CFBundlePackageType*) printf '%s\n' APPL ;;
    *WheelBrandResourceVersion*) printf '%s\n' 1 ;;
    *LSUIElement*) printf '%s\n' true ;;
    *) printf '%s\n' 0123456789012345678901234567890123456789 ;;
esac
EOF

cat >"$fake_bin/codesign" <<'EOF'
#!/usr/bin/env bash
if [[ "${WHEEL_SLOT_TEST_POSTFLIGHT_SIGNATURE_FAILURE:-0}" == 1 \
    && -e "$WHEEL_SLOT_TEST_SIGNATURE_MARKER" ]]; then
    exit 1
fi
if [[ "$1" == "--verify" ]]; then
    exit 0
fi
printf '%s\n' 'Identifier=dev.gogolumo.Wheel' \
    'Authority=Apple Development: Redacted' >&2
EOF

cat >"$fake_bin/pgrep" <<'EOF'
#!/usr/bin/env bash
if [[ "${WHEEL_SLOT_TEST_APP_RUNNING:-0}" == 1 \
    || -e "$WHEEL_SLOT_TEST_APP_MARKER" ]]; then
    printf '%s\n' 777
fi
EOF

cat >"$fake_bin/ps" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$WHEEL_SLOT_TEST_APP_EXECUTABLE"
EOF

cat >"$fake_bin/swift" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$WHEEL_SLOT_TEST_LOG"
emit_private_diagnostics() {
    printf '%s\n' \
        "private path: $PWD/private-account/Wheel" \
        "identity: Apple Development: Private Person" >&2
}
if [[ "$*" == *"run wheel-evidence-check --signed-build-only "* \
    && "${WHEEL_SLOT_TEST_PREFLIGHT_SOURCE_FAILURE:-0}" == 1 ]]; then
    emit_private_diagnostics
    exit 1
fi
if [[ "$*" == *"run wheel-evidence-check --signed-build-only "* \
    && "${WHEEL_SLOT_TEST_POSTFLIGHT_SOURCE_FAILURE:-0}" == 1 ]]; then
    signed_checks="$(grep -c 'run wheel-evidence-check --signed-build-only ' "$WHEEL_SLOT_TEST_LOG")"
    if [[ "$signed_checks" -ge 2 ]]; then
        emit_private_diagnostics
        exit 1
    fi
fi
if [[ "$*" == *"run wheel-evidence-check --require-run "* \
    && "${WHEEL_SLOT_TEST_EVIDENCE_FAILURE:-0}" == 1 ]]; then
    emit_private_diagnostics
    exit 1
fi
if [[ "$*" == *"run wheel-evidence-check --require-run "* \
    && "${WHEEL_SLOT_TEST_ACCEPTANCE_APP_RUNNING:-0}" == 1 ]]; then
    : >"$WHEEL_SLOT_TEST_APP_MARKER"
fi
if [[ "$*" == *"run wheel-input-spike "* ]]; then
    summary=""
    previous=""
    for argument in "$@"; do
        if [[ "$previous" == "--summary-json" ]]; then
            summary="$argument"
            break
        fi
        previous="$argument"
    done
    [[ -n "$summary" ]]
    if [[ "${WHEEL_SLOT_TEST_SKIP_SUMMARY:-0}" == 0 ]]; then
        printf '%s\n' '{}' >"$summary"
    fi
    exit "${WHEEL_SLOT_TEST_CAPTURE_EXIT:-0}"
fi
EOF
chmod +x "$fake_bin/git" "$fake_bin/swift" "$fake_bin/uname" \
    "$fake_bin/plutil" "$fake_bin/codesign" "$fake_bin/pgrep" "$fake_bin/ps"
export WHEEL_SLOT_TEST_APP_EXECUTABLE="$app/Contents/MacOS/Wheel"
export WHEEL_SLOT_TEST_APP_MARKER="$app_launch_marker"

cat >"$capture_executable" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "capture-harness $*" >>"$WHEEL_SLOT_TEST_LOG"
summary=""
previous=""
for argument in "$@"; do
    if [[ "$previous" == "--summary-json" ]]; then
        summary="$argument"
        break
    fi
    previous="$argument"
done
[[ -n "$summary" ]]
if [[ "${WHEEL_SLOT_TEST_SKIP_SUMMARY:-0}" == 0 ]]; then
    if [[ "${WHEEL_SLOT_TEST_EMPTY_SUMMARY:-0}" == 1 ]]; then
        : >"$summary"
    else
        printf '%s\n' '{}' >"$summary"
    fi
fi
if [[ "${WHEEL_SLOT_TEST_POSTFLIGHT_SIGNATURE_FAILURE:-0}" == 1 ]]; then
    : >"$WHEEL_SLOT_TEST_SIGNATURE_MARKER"
fi
if [[ "${WHEEL_SLOT_TEST_POSTFLIGHT_APP_RUNNING:-0}" == 1 ]]; then
    : >"$WHEEL_SLOT_TEST_APP_MARKER"
fi
if [[ "${WHEEL_SLOT_TEST_LOCK_RELEASE_FAILURE:-0}" == 1 ]]; then
    : >"$WHEEL_SLOT_TEST_SLOT_LOCK/foreign"
fi
exit "${WHEEL_SLOT_TEST_CAPTURE_EXIT:-0}"
EOF
chmod +x "$capture_executable"

assert_failure() {
    local expected="$1"
    shift
    local output
    if output="$({ "$@"; } 2>&1)"; then
        fail "invalid slot invocation unexpectedly passed"
    fi
    [[ "$output" == "SPIKE-001 physical slot FAILED: $expected" ]] \
        || fail "slot runner emitted an unexpected diagnostic"
    [[ "$output" != *"$test_root"* \
        && "$output" != *"private-account"* \
        && "$output" != *"Private Person"* ]] \
        || fail "slot runner exposed private filesystem data"
}

slots=(caps-lock-built-in caps-lock-external right-option-built-in right-option-external)
for slot in "${slots[@]}"; do
    summary="$test_root/$slot.json"
    : >"$invocation_log"
    PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
        WHEEL_SLOT_TEST_SIGNATURE_MARKER="$signature_marker" \
        bash "$script" "$slot" "$summary" "$signed_build_evidence" \
        || fail "canonical slot failed"

    expected_trigger="right-option"
    expected_evidence_trigger="rightOption"
    [[ "$slot" == caps-lock-* ]] && expected_trigger="caps-lock"
    [[ "$slot" == caps-lock-* ]] && expected_evidence_trigger="capsLock"
    expected="run wheel-evidence-check --signed-build-only $signed_build_evidence
capture-harness --trigger $expected_trigger --sequences 100 --label $slot --shareable-output --source-revision 0123456789012345678901234567890123456789 --summary-json $summary
run wheel-evidence-check --signed-build-only $signed_build_evidence
run wheel-evidence-check --require-run $slot $expected_evidence_trigger --expected-trigger $expected_trigger --expected-sequence-target 100 --expected-source-revision 0123456789012345678901234567890123456789 $summary"
    [[ "$(<"$invocation_log")" == "$expected" ]] \
        || fail "canonical slot arguments changed"
    [[ ! -e "$slot_lock" ]] || fail "successful slot left the process lock"
done

preflight_summary="$test_root/preflight-private.json"
: >"$invocation_log"
assert_failure "signed-build evidence preflight failed" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_PREFLIGHT_SOURCE_FAILURE=1 \
    bash "$script" right-option-built-in "$preflight_summary" \
    "$signed_build_evidence"
[[ ! -e "$preflight_summary" && ! -L "$preflight_summary" ]] \
    || fail "failed signed-build preflight left evidence"

release_failure_summary="$test_root/release-failure.json"
assert_failure "process lock could not be released" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_LOCK_RELEASE_FAILURE=1 \
    WHEEL_SLOT_TEST_SLOT_LOCK="$slot_lock" \
    bash "$script" caps-lock-built-in "$release_failure_summary" "$signed_build_evidence"
[[ ! -e "$release_failure_summary" && ! -L "$release_failure_summary" ]] \
    || fail "failed lock release left apparently accepted evidence"
[[ -f "$slot_lock/foreign" ]] \
    || fail "lock release failure fixture was not preserved"
rm "$slot_lock/foreign"
rmdir "$slot_lock"

mkdir "$acquisition_lock"
acquisition_summary="$test_root/acquisition-in-progress.json"
assert_failure "physical slot acquisition is already in progress" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    bash "$script" caps-lock-built-in "$acquisition_summary" "$signed_build_evidence"
[[ -d "$acquisition_lock" && ! -L "$acquisition_lock" ]] \
    || fail "rejected acquisition removed another process guard"
[[ ! -e "$acquisition_summary" ]] \
    || fail "rejected acquisition created evidence"
rmdir "$acquisition_lock"

mkdir "$slot_lock"
sleep 30 &
lock_owner=$!
printf '%s\n' "$lock_owner" >"$slot_lock/pid"
locked_summary="$test_root/concurrent-slot.json"
assert_failure "another physical slot is already running" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    bash "$script" caps-lock-built-in "$locked_summary" "$signed_build_evidence"
[[ -d "$slot_lock" && ! -L "$slot_lock" ]] \
    || fail "rejected concurrent slot removed another process lock"
[[ ! -e "$locked_summary" ]] \
    || fail "rejected concurrent slot created evidence"
kill "$lock_owner"
wait "$lock_owner" 2>/dev/null || true
rm "$slot_lock/pid"
rmdir "$slot_lock"

mkdir "$slot_lock"
printf '%s\n' 999999999 >"$slot_lock/pid"
stale_summary="$test_root/stale-slot.json"
PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_SIGNATURE_MARKER="$signature_marker" \
    bash "$script" caps-lock-built-in "$stale_summary" "$signed_build_evidence" \
    || fail "stale process lock was not recovered"
[[ -s "$stale_summary" ]] || fail "recovered slot did not create evidence"
[[ ! -e "$slot_lock" ]] || fail "recovered slot left the process lock"

mkdir "$slot_lock"
printf '%s\n' invalid >"$slot_lock/pid"
malformed_summary="$test_root/malformed-lock.json"
assert_failure "another physical slot is already running" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    bash "$script" caps-lock-built-in "$malformed_summary" "$signed_build_evidence"
[[ -f "$slot_lock/pid" ]] || fail "malformed lock was removed"
rm "$slot_lock/pid"
rmdir "$slot_lock"

running_summary="$test_root/running-app.json"
assert_failure "quit Wheel.app before a physical slot" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_APP_RUNNING=1 \
    bash "$script" caps-lock-built-in "$running_summary" "$signed_build_evidence"
[[ ! -e "$running_summary" ]] \
    || fail "preflight process isolation created evidence"

started_summary="$test_root/started-app.json"
: >"$invocation_log"
rm -f "$app_launch_marker"
set +e
PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_POSTFLIGHT_APP_RUNNING=1 \
    bash "$script" right-option-built-in "$started_summary" "$signed_build_evidence" \
    >/dev/null 2>&1
started_exit=$?
set -e
[[ "$started_exit" -ne 0 ]] \
    || fail "capture accepted evidence after Wheel.app started"
[[ ! -e "$started_summary" && ! -L "$started_summary" ]] \
    || fail "concurrent Wheel.app left rejected evidence"
[[ "$(<"$invocation_log")" != *"run wheel-evidence-check --require-run"* ]] \
    || fail "concurrent Wheel.app continued into evidence postflight"
rm -f "$app_launch_marker"

acceptance_summary="$test_root/acceptance-race.json"
: >"$invocation_log"
set +e
PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_ACCEPTANCE_APP_RUNNING=1 \
    bash "$script" right-option-external "$acceptance_summary" "$signed_build_evidence" \
    >/dev/null 2>&1
acceptance_exit=$?
set -e
[[ "$acceptance_exit" -ne 0 ]] \
    || fail "postflight Wheel.app race unexpectedly passed"
[[ ! -e "$acceptance_summary" && ! -L "$acceptance_summary" ]] \
    || fail "postflight Wheel.app race left rejected evidence"
[[ "$(<"$invocation_log")" == *"run wheel-evidence-check --require-run right-option-external"* ]] \
    || fail "postflight Wheel.app race did not reach final acceptance"
rm -f "$app_launch_marker"

tampered_summary="$test_root/tampered-artifact.json"
: >"$invocation_log"
rm -f "$signature_marker"
set +e
PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_SIGNATURE_MARKER="$signature_marker" \
    WHEEL_SLOT_TEST_POSTFLIGHT_SIGNATURE_FAILURE=1 \
    bash "$script" caps-lock-built-in "$tampered_summary" "$signed_build_evidence" \
    >/dev/null 2>&1
tampered_exit=$?
set -e
[[ "$tampered_exit" -ne 0 ]] \
    || fail "mutated signed artifact unexpectedly passed postflight"
[[ ! -e "$tampered_summary" && ! -L "$tampered_summary" ]] \
    || fail "mutated signed artifact left rejected evidence"
[[ "$(<"$invocation_log")" != *"run wheel-evidence-check --require-run"* ]] \
    || fail "mutated signed artifact continued into evidence postflight"

changed_source_summary="$test_root/changed-source.json"
: >"$invocation_log"
assert_failure "signed-build evidence postflight failed" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_POSTFLIGHT_SOURCE_FAILURE=1 \
    bash "$script" caps-lock-built-in "$changed_source_summary" \
    "$signed_build_evidence"
[[ ! -e "$changed_source_summary" && ! -L "$changed_source_summary" ]] \
    || fail "changed source left rejected evidence"
[[ "$(grep -c 'run wheel-evidence-check --signed-build-only ' "$invocation_log")" -eq 2 ]] \
    || fail "signed source was not checked before and after capture"
[[ "$(<"$invocation_log")" != *"run wheel-evidence-check --require-run"* ]] \
    || fail "changed source continued into evidence postflight"

rejected_summary="$test_root/rejected-evidence.json"
: >"$invocation_log"
assert_failure "capture evidence postflight failed" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_EVIDENCE_FAILURE=1 \
    bash "$script" right-option-built-in "$rejected_summary" \
    "$signed_build_evidence"
[[ ! -e "$rejected_summary" && ! -L "$rejected_summary" ]] \
    || fail "invalid captured evidence remained on disk"

failed_capture_summary="$test_root/failed-capture.json"
: >"$invocation_log"
set +e
PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_CAPTURE_EXIT=2 \
    bash "$script" caps-lock-external "$failed_capture_summary" "$signed_build_evidence"
failed_capture_exit=$?
set -e
[[ "$failed_capture_exit" -eq 2 ]] \
    || fail "failed capture status was not preserved"
[[ ! -e "$failed_capture_summary" && ! -L "$failed_capture_summary" ]] \
    || fail "failed capture left non-evidence output"
[[ "$(<"$invocation_log")" != *"run wheel-evidence-check --require-run"* ]] \
    || fail "failed capture continued into evidence postflight"

missing_summary="$test_root/missing-summary.json"
assert_failure "input spike did not create evidence" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_SKIP_SUMMARY=1 \
    bash "$script" caps-lock-built-in "$missing_summary" "$signed_build_evidence"

empty_summary="$test_root/empty-summary.json"
assert_failure "input spike did not create evidence" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_EMPTY_SUMMARY=1 \
    bash "$script" caps-lock-external "$empty_summary" "$signed_build_evidence"
[[ ! -e "$empty_summary" && ! -L "$empty_summary" ]] \
    || fail "empty capture output remained on disk"

interrupted_summary="$test_root/interrupted.json"
: >"$invocation_log"
set +e
PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_CAPTURE_EXIT=130 \
    bash "$script" right-option-external "$interrupted_summary" "$signed_build_evidence"
interrupted_exit=$?
set -e
[[ "$interrupted_exit" -eq 130 && -s "$interrupted_summary" ]] \
    || fail "interrupted physical slot did not preserve partial evidence status"
[[ "$(<"$invocation_log")" == *"run wheel-evidence-check --signed-build-only $signed_build_evidence"$'\n'"run wheel-evidence-check --require-run right-option-external"* ]] \
    || fail "interrupted physical slot skipped signed-source postflight"
[[ "$(<"$invocation_log")" == *"run wheel-evidence-check --require-run right-option-external rightOption --expected-trigger right-option --expected-sequence-target 100 --expected-source-revision 0123456789012345678901234567890123456789 $interrupted_summary" ]] \
    || fail "interrupted physical slot skipped evidence postflight"

assert_failure "unsupported physical slot" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    bash "$script" private-device-name "$test_root/invalid.json" "$signed_build_evidence"

assert_failure "summary destination must be outside the source checkout" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    bash "$script" caps-lock-built-in "$repo_root/private.json" "$signed_build_evidence"

touch "$test_root/existing.json"
assert_failure "summary destination must not already exist" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    bash "$script" caps-lock-built-in "$test_root/existing.json" "$signed_build_evidence"

assert_failure "signed-build evidence is unavailable" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    bash "$script" caps-lock-built-in "$test_root/missing-build.json" \
    "$test_root/missing-signed-build.json"

assert_failure "signed-build evidence must be outside the source checkout" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    bash "$script" caps-lock-built-in "$test_root/inside-build.json" \
    "$repo_root/Package.swift"

assert_failure "source worktree must be clean before a physical slot" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_DIRTY=1 \
    bash "$script" caps-lock-built-in "$test_root/dirty.json" "$signed_build_evidence"

assert_failure "current source revision must equal the published branch head" \
    env PATH="$fake_bin:$PATH" WHEEL_SLOT_TEST_LOG="$invocation_log" \
    WHEEL_SLOT_TEST_UPSTREAM=abcdefabcdefabcdefabcdefabcdefabcdefabcd \
    bash "$script" right-option-built-in "$test_root/diverged.json" "$signed_build_evidence"

[[ ! -e "$slot_lock" ]] || fail "failed slot left the process lock"

echo "SPIKE-001 physical slot tests PASS"
