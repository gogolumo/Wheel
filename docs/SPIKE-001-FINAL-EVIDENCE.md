# SPIKE-001 — Final feasibility evidence gate

Status: **PHYSICAL EVIDENCE REQUIRED — no GO/ADJUST/STOP decision yet**

This document closes the gap between automated feasibility evidence and the physical Mac evidence required to finish SPIKE-001 honestly.

## Question

Can Wheel use public macOS APIs to observe a global trigger plus pointer displacement, classify a gesture as LEFT / RIGHT / NONE with interactive latency, remain listen-only, recover safely, and avoid collecting unnecessary user data?

Canonical navigation semantics remain:

- LEFT = previous
- RIGHT = next

Radial selection experiments do not change that contract in SPIKE-001.

## Reused implementation evidence

SPIKE-001 does not create a second input stack. The final branch reuses the newer input feasibility infrastructure already present in the SPIKE-002 stack:

- `GlobalInputMonitor`
- `HorizontalGestureClassifier`
- `InputSpikeRunStatistics`
- `InputSpikeRunSummary`
- `InputSpikeEvidenceAssessment`
- `wheel-input-spike`
- `wheel-evidence-check`

The monitor is listen-only. Evidence is aggregate and must not persist typed text, raw key history, window contents, screenshots, filenames, document contents, URLs, browser history, absolute pointer coordinates, or hardware serial numbers.
The checker rejects unrecognized top-level JSON fields so an export cannot carry
unreviewed metadata alongside the approved aggregate schema.

## Automated acceptance

Before a final decision, GitHub Actions must pass the package build, tests, and `wheel-demo`. Classifier coverage must include:

- clear LEFT and RIGHT
- below-threshold NONE
- exact distance threshold
- exact dominance threshold
- very large displacement
- origin/noise samples
- small movement in either direction
- final displacement after reversal
- no movement
- duration-independent classification

Newer GestureSession/QA work may be cited for single-active-session and stale-callback invariants; do not duplicate those implementations solely for this spike.

## Required physical run

From a Mac with Input Monitoring permission, fetch the review branch and first
create the signed-build attestation. The preparation command requires a clean,
published checkout and writes its privacy-safe JSON outside the repository:

```bash
cd ~/Documents/Wheel
git fetch origin
git switch fix/SPIKE-001-signed-capture-harness
git pull --ff-only
git status --short

WHEEL_CODESIGN_IDENTITY="APPLE IDENTITY" \
  bash scripts/prepare-spike-001-physical.sh
```

Preparation deliberately replaces raw build and verification diagnostics with
generic failures. Its shareable output never includes the signing identity or
local artifact paths.

The `git status --short` output must be empty. The preparation command must end
with `SPIKE-001 physical preparation PASS` and create
`../spike-001-signed-build.json`. Do not move that file into the checkout:
doing so would make the source tree dirty and invalidate the attestation.
The preparation command deliberately has no custom destination option: the
slot and finalizer handoff relies on this one canonical parent-directory layout
without printing private filesystem paths.
The successful preparation output must direct the operator to the same four
canonical slot commands shown below; the standalone diagnostics GUI does not
produce the evidence files required by this gate.

Run four independent 100-sequence slots. Keep an external tally of deliberate
attempts because a completely missed trigger cannot report itself. If 100
physical attempts finish before 100 sequences are observed, press Control-C so
the partial JSON records the miss.

```bash
bash scripts/run-spike-001-slot.sh caps-lock-built-in
bash scripts/run-spike-001-slot.sh caps-lock-external
bash scripts/run-spike-001-slot.sh right-option-built-in
bash scripts/run-spike-001-slot.sh right-option-external
```

Each slot command first validates `../spike-001-signed-build.json` against the
current clean checkout. It fails closed before listening for input if the
signed-build evidence is missing, malformed, stale, or was produced from a
different revision.
Capture runs through `WheelInputSpike` embedded in and signed with the staged
`Wheel.app`, rather than compiling or launching a separate `swift run` binary.
The signed-build verifier checks both the outer background application and this
exact bundled capture executable against Apple's code-signing trust anchor and
requires its dedicated `dev.gogolumo.Wheel.InputSpike` signing identifier.
The slot runner repeats that verification immediately before capture and again
before accepting the resulting JSON, so replacing or damaging either signed
artifact after preparation fails closed.
Any JSON rejected by the artifact, signed-build, or capture-evidence postflight
is removed, so it cannot be mistaken for accepted evidence or block a clean
retry of the same canonical slot. Missing, empty, and symbolic-link capture
outputs also fail closed without leaving an unusable destination behind.
After capture, the runner revalidates the signed-build evidence against the
still-clean, still-published checkout, then validates that a non-empty
privacy-safe JSON was created for the expected trigger, canonical slot, and
100-sequence target. The export records the exact 40-character source revision;
the final profile rejects a run whose revision differs from the signed-build
attestation, so an older physical export cannot be paired with a newer build.
This postflight runs for both a completed slot and a
Control-C partial export before the interrupt status is returned.
The slot postflight checks the revision immediately, rather than waiting for
the final four-file batch, so a detached export fails while the run context is
still available.
An unexpected capture failure is not evidence: the runner removes any output
created for that failed attempt and preserves the capture exit status, allowing
the same canonical slot to be retried without a misleading stale JSON file.

The slot runner fixes the trigger, label, 100-sequence target, and default
external JSON destination for each approved slot. It rejects a dirty or
unpublished checkout, an existing destination, and output inside the source
tree. It also requires the main Wheel application to remain stopped throughout
capture and postflight: otherwise two global monitors could make the
reliability measurement non-isolated. The runner checks the exact Wheel
executable before capture, after capture, and immediately before acceptance;
a detected conflict discards the resulting JSON. These checkpoints do not
replace the operator's responsibility to keep Wheel closed for the entire run.
The runner also holds an atomic single-slot lock, so two canonical slot commands
cannot install overlapping capture monitors. The lock is released on normal
completion, failure, and the documented Control-C partial-export path.
Evidence-checker and Swift toolchain diagnostics are suppressed by the runner;
fixed failures keep shareable terminal output free of local checkout paths and
signing identities. The runner also enables the capture harness's
`--shareable-output` mode, which omits absolute JSON paths, pointer coordinates,
displacements, and underlying system error descriptions while retaining
reviewed aggregate progress.
After an untrappable termination, the next invocation safely recovers a lock
whose recorded owner process is no longer alive. It never removes an active or
malformed lock automatically.
An atomic acquisition guard serializes both normal acquisition and stale-lock
recovery, closing the race between simultaneous recovery attempts.
Failure to verify or release either lock invalidates the run and removes its
JSON rather than leaving apparently accepted evidence behind.
Built-in/external remains an operator-selected condition; the runner does
not query or retain a device name, serial number, vendor, or product identifier.

For every slot, exercise Finder, Chrome, VS Code, full-screen, sleep/wake, and
timeout recovery; review event order, intended versus observed direction,
stuck state, and native side effects. Record at least 120 seconds of the run.
Only after reviewing those observations may the operator replace
`RECORDING_SECONDS_AFTER_REVIEW` with the measured whole-second recording
duration and `DECISION_AFTER_REVIEW` with the actual decision. The canonical
gate passes only for a reviewed `go`;
`adjust` and `stop` remain valid recorded decisions but deliberately fail the
GO gate.

After all five JSON files are in the parent directory, run the fail-closed
canonical finalizer. Supply the actual reviewed decision; never use `go` before
the recording and written observations justify it:

```bash
bash scripts/finalize-spike-001-evidence.sh .. RECORDING_SECONDS_AFTER_REVIEW DECISION_AFTER_REVIEW \
  --confirm-100-attempts-per-run \
  --confirm-all-scenarios \
  --confirm-all-reviews \
  --confirm-clean-account
```

The script requires the exact four run filenames plus signed-build evidence,
constructs the complete scenario/review matrix without globs, suppresses local
compiler paths, records a private SHA-256 integrity snapshot before and after
the assessment, and preserves the checker's GO/ADJUST/STOP exit status. Any
evidence mutation during the final assessment fails closed without printing
paths or hashes. A second regular-file check also rejects a same-content
replacement with a symbolic link that would not change the digest. The
four confirmation flags are explicit operator attestations; omit any one and
the checker will not run. The expanded command below documents the equivalent
checker invocation.

```bash
run_labels=(caps-lock-built-in caps-lock-external right-option-built-in right-option-external)
scenarios=(finder chrome vscode full-screen sleep-wake timeout-recovery)
reviews=(event-order intended-vs-observed stuck-state side-effects)
scenario_args=()
review_args=()
for run_label in "${run_labels[@]}"; do
  for scenario in "${scenarios[@]}"; do
    scenario_args+=(--attest-run-scenario "$run_label" "$scenario")
  done
  for review in "${reviews[@]}"; do
    review_args+=(--attest-run-review "$run_label" "$review")
  done
done

swift run wheel-evidence-check \
  --profile spike-001-final \
  --attempt-count caps-lock-built-in 100 \
  --attempt-count caps-lock-external 100 \
  --attempt-count right-option-built-in 100 \
  --attempt-count right-option-external 100 \
  "${scenario_args[@]}" \
  "${review_args[@]}" \
  --attest-environment clean-account \
  --signed-build-evidence ../spike-001-signed-build.json \
  --recording-duration-seconds RECORDING_SECONDS_AFTER_REVIEW \
  --record-decision DECISION_AFTER_REVIEW \
  ../caps-lock-built-in.json \
  ../caps-lock-external.json \
  ../right-option-built-in.json \
  ../right-option-external.json
```

The profile supplies the fixed trigger, named-slot, target, reliability,
direction-coverage, latency, scenario, review, recording, and decision
requirements. It intentionally does not supply `--attempt-count`; each physical
slot needs an explicit operator attestation. A valid interrupted export that was
configured for 100 sequences and contains 99 observed sequences can satisfy the
aggregate 99/100 criterion, but the operator must still report that 100
deliberate attempts were made. The checker cannot independently prove a missed
trigger, physical device identity, scenario execution, stuck state, or native
side effects.

The three direction requirements prevent a run containing only one classifier
result from passing as the physical LEFT / RIGHT / NONE exercise. They prove
only aggregate coverage; the operator still records intended versus observed
directions and any wrong result in the manual matrix.

During each slot's 100 deliberate sequences, alternate LEFT and RIGHT movements
and include several intentional below-threshold releases to exercise NONE.
Record any focus theft, clicks, pointer warping, typed characters, unintended
navigation, stuck trigger state, missed deliberate attempt, and Caps Lock state
change.

The JSON's `observed sequences` is not by itself proof that 99 of 100 deliberate physical attempts were observed: the operator must also report the number of deliberate attempts and any misses/side effects.

## Sleep/wake and recovery gate

Before final GO, physical evidence must also show that after sleep/wake the monitor can accept a fresh gesture without a stuck held/tracking state. Any event-tap recovery observed during the run must leave the next gesture usable. If recovery cannot be induced safely, automated recovery coverage plus a normal physical sleep/wake pass may be recorded separately; do not claim an induced physical recovery that did not happen.

## Decision rule

Record exactly one final decision only after the physical evidence exists:

- **GO**: required physical reliability and latency pass, no destructive/native side effects, lifecycle/recovery evidence is acceptable, privacy constraints hold.
- **ADJUST**: the public-API approach is viable but one or more thresholds, trigger choices, lifecycle details, or conflict policies require a bounded change.
- **STOP**: no tested public-API path can satisfy the feasibility criteria without unacceptable conflicts or reliability/privacy failure.

CI success alone is never a GO decision.

## Current blocker

The remaining blocker is physical Mac evidence. Until that evidence is attached and assessed, SPIKE-001 must remain in Review & Test/Blocked rather than Done.
