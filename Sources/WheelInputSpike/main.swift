import Darwin
import Dispatch
import Foundation
import WheelDomain
import WheelMacOS

private struct Arguments {
    var triggerType: TriggerType = .capsLock
    var minimumDistance = 80.0
    var dominanceRatio = 1.5
    var sequenceTarget = 100
    var runLabel = "unlabelled"
    var verboseEvents = false
    var shareableOutput = false
    var mouseButtonNumber: Int64 = 3
    var summaryJSONPath: String?
    var sourceRevision: String?

    init(_ rawArguments: ArraySlice<String>) throws {
        var index = rawArguments.startIndex

        while index < rawArguments.endIndex {
            let argument = rawArguments[index]

            switch argument {
            case "--trigger":
                index = rawArguments.index(after: index)
                guard index < rawArguments.endIndex else {
                    throw ArgumentError.missingValue("--trigger")
                }
                triggerType = try Self.parseTrigger(rawArguments[index])
            case "--distance":
                index = rawArguments.index(after: index)
                guard
                    index < rawArguments.endIndex,
                    let value = Double(rawArguments[index]),
                    value > 0
                else {
                    throw ArgumentError.invalidValue("--distance")
                }
                minimumDistance = value
            case "--dominance":
                index = rawArguments.index(after: index)
                guard
                    index < rawArguments.endIndex,
                    let value = Double(rawArguments[index]),
                    value >= 1
                else {
                    throw ArgumentError.invalidValue("--dominance")
                }
                dominanceRatio = value
            case "--sequences":
                index = rawArguments.index(after: index)
                guard
                    index < rawArguments.endIndex,
                    let value = Int(rawArguments[index]),
                    value > 0
                else {
                    throw ArgumentError.invalidValue("--sequences")
                }
                sequenceTarget = value
            case "--label":
                index = rawArguments.index(after: index)
                guard
                    index < rawArguments.endIndex,
                    InputEvidenceRunLabel.validationError(
                        for: String(rawArguments[index])
                    ) == nil
                else {
                    throw ArgumentError.invalidValue("--label")
                }
                runLabel = String(rawArguments[index])
            case "--verbose-events":
                verboseEvents = true
            case "--shareable-output":
                shareableOutput = true
            case "--mouse-button":
                index = rawArguments.index(after: index)
                guard
                    index < rawArguments.endIndex,
                    let value = Int64(rawArguments[index]),
                    value >= 3
                else {
                    throw ArgumentError.invalidValue("--mouse-button")
                }
                mouseButtonNumber = value
            case "--summary-json":
                index = rawArguments.index(after: index)
                guard index < rawArguments.endIndex, !rawArguments[index].isEmpty else {
                    throw ArgumentError.missingValue("--summary-json")
                }
                summaryJSONPath = String(rawArguments[index])
            case "--source-revision":
                index = rawArguments.index(after: index)
                guard
                    index < rawArguments.endIndex,
                    rawArguments[index].range(
                        of: "^[0-9a-f]{40}$",
                        options: .regularExpression
                    ) != nil
                else {
                    throw ArgumentError.invalidValue("--source-revision")
                }
                sourceRevision = String(rawArguments[index])
            case "--help", "-h":
                Self.printUsage()
                exit(EXIT_SUCCESS)
            default:
                throw ArgumentError.unknownArgument(String(argument))
            }

            index = rawArguments.index(after: index)
        }
    }

    private static func parseTrigger(_ value: String) throws -> TriggerType {
        switch value {
        case "caps-lock":
            return .capsLock
        case "right-option":
            return .rightOption
        case "mouse-side-button":
            return .mouseSideButton
        default:
            throw ArgumentError.invalidValue("--trigger")
        }
    }

    static func printUsage() {
        print(
            """
            Usage: wheel-input-spike [options]

              --trigger TYPE                    caps-lock, right-option, or mouse-side-button
              --mouse-button NUMBER             Auxiliary mouse button number (default: 3)
              --distance POINTS                 Minimum horizontal travel (default: 80)
              --dominance RATIO                 Horizontal/vertical ratio (default: 1.5)
              --sequences COUNT                 Stop after observed sequences (default: 100)
              --label TEXT                      Privacy-safe label for this test run
              --verbose-events                  Print every pointer-movement event
              --shareable-output                Redact coordinates, paths, and system errors
              --summary-json PATH               Write privacy-safe aggregate evidence as JSON
              --source-revision SHA             Bind evidence to an exact 40-character Git revision
              --help                            Show this help
            """
        )
    }
}

private enum ArgumentError: Error, CustomStringConvertible {
    case missingValue(String)
    case invalidValue(String)
    case unknownArgument(String)

    var description: String {
        switch self {
        case let .missingValue(argument):
            return "Missing value for \(argument)."
        case let .invalidValue(argument):
            return "Invalid value for \(argument)."
        case let .unknownArgument(argument):
            return "Unknown argument: \(argument)."
        }
    }
}

private func format(_ displacement: PointerDisplacement) -> String {
    String(
        format: "dx=%+.1f dy=%+.1f",
        displacement.horizontal,
        displacement.vertical
    )
}

private let processStartedAt = ProcessInfo.processInfo.systemUptime

private func log(_ message: String) {
    let elapsed = ProcessInfo.processInfo.systemUptime - processStartedAt
    print(String(format: "[%8.3f] %@", elapsed, message))
}

private let arguments: Arguments
do {
    arguments = try Arguments(CommandLine.arguments.dropFirst())
} catch {
    fputs("Error: \(error)\n\n", stderr)
    Arguments.printUsage()
    exit(EXIT_FAILURE)
}

print("Wheel M1 global-input spike")
print("Trigger: \(arguments.triggerType.rawValue)")
print(
    "Classifier: distance >= \(arguments.minimumDistance), "
        + "horizontal dominance >= \(arguments.dominanceRatio)x"
)
print("Run label: \(arguments.runLabel)")
print("Observed-sequence target: \(arguments.sequenceTarget)")
if arguments.triggerType == .mouseSideButton {
    print("Configured mouse side button: \(arguments.mouseButtonNumber)")
}
print("Verbose event logging: \(arguments.verboseEvents ? "enabled" : "disabled")")
print("Mode: listen-only; Wheel will not block or rewrite input.\n")

if !InputMonitoringPermission.isGranted {
    print("Input Monitoring permission is not granted. Requesting it now…")

    guard InputMonitoringPermission.request() else {
        print(
            """

            Permission is still unavailable.
            Enable Xcode (or Terminal, when running there) in:
            System Settings > Privacy & Security > Input Monitoring

            Restart the host app, then run the spike again.
            """
        )
        exit(2)
    }
}

let classifier = HorizontalGestureClassifier(
    minimumHorizontalDistance: arguments.minimumDistance,
    minimumDominanceRatio: arguments.dominanceRatio
)
let monitor = GlobalInputMonitor(
    configuration: .init(
        triggerType: arguments.triggerType,
        classifier: classifier,
        mouseButtonNumber: arguments.mouseButtonNumber
    )
)
var statistics = InputSpikeRunStatistics()

private func formatMilliseconds(_ value: Double?) -> String {
    guard let value else {
        return "n/a"
    }

    return String(format: "%.2f ms", value)
}

private func printSummary(
    statistics: InputSpikeRunStatistics,
    arguments: Arguments
) {
    print(
        """

        --- SPIKE RUN SUMMARY ---
        label: \(arguments.runLabel)
        observed sequences: \(statistics.completedSequenceCount)/\(arguments.sequenceTarget)
        LEFT / RIGHT / NONE: \(statistics.leftCount) / \(statistics.rightCount) / \(statistics.noneCount)
        pointer movement events: \(statistics.pointerMovementCount)
        callback samples: \(statistics.callbackSampleCount)
        median callback latency: \(formatMilliseconds(statistics.medianCallbackLatencyMilliseconds))
        event-tap recoveries: \(statistics.eventTapRecoveryCount)

        This is measurement evidence, not an automatic GO decision. Compare it
        with the number of deliberate physical attempts and record conflicts,
        stuck states, device/app conditions, and side effects separately.
        """
    )
}

private func writeSummaryJSON(
    statistics: InputSpikeRunStatistics,
    arguments: Arguments,
    completionReason: InputSpikeRunSummary.CompletionReason
) throws {
    guard let path = arguments.summaryJSONPath else { return }
    let summary = InputSpikeRunSummary(
        runLabel: arguments.runLabel,
        trigger: arguments.triggerType,
        minimumHorizontalDistance: arguments.minimumDistance,
        minimumDominanceRatio: arguments.dominanceRatio,
        mouseButtonNumber: arguments.triggerType == .mouseSideButton
            ? arguments.mouseButtonNumber
            : nil,
        sequenceTarget: arguments.sequenceTarget,
        statistics: statistics,
        completionReason: completionReason,
        sourceRevision: arguments.sourceRevision
    )
    let url = URL(fileURLWithPath: path)
    try summary.encodedJSON().write(to: url, options: .atomic)
    print(
        InputSpikeConsoleOutput.evidenceJSON(
            path: url.path,
            shareableOutput: arguments.shareableOutput
        )
    )
}

private func finishRun(
    statistics: InputSpikeRunStatistics,
    arguments: Arguments,
    completionReason: InputSpikeRunSummary.CompletionReason,
    exitCode: Int32
) -> Never {
    printSummary(statistics: statistics, arguments: arguments)
    do {
        try writeSummaryJSON(
            statistics: statistics,
            arguments: arguments,
            completionReason: completionReason
        )
    } catch {
        let message = InputSpikeConsoleOutput.jsonWriteFailure(
            errorDescription: String(describing: error),
            shareableOutput: arguments.shareableOutput
        )
        fputs(message, stderr)
        exit(4)
    }
    exit(exitCode)
}

monitor.onEvent = { event in
    switch event {
    case let .callbackObserved(latencyMilliseconds):
        statistics.recordCallbackLatency(milliseconds: latencyMilliseconds)
    case let .modifierSignal(keyCode, sampledDown, alphaShiftEnabled):
        log(
            "signal keyCode=\(keyCode) "
                + "sampledDown=\(sampledDown) "
                + "alphaShift=\(alphaShiftEnabled)"
        )
    case let .mouseButtonSignal(buttonNumber, isDown, matchesConfiguredButton):
        if arguments.verboseEvents || matchesConfiguredButton {
            log(
                "mouse-button number=\(buttonNumber) "
                    + "edge=\(isDown ? "DOWN" : "UP") "
                    + "matched=\(matchesConfiguredButton)"
            )
        }
    case let .triggerBegan(origin):
        log(
            InputSpikeConsoleOutput.triggerBegan(
                x: origin.x,
                y: origin.y,
                shareableOutput: arguments.shareableOutput
            )
        )
    case let .pointerMoved(displacement):
        statistics.recordPointerMovement()
        if arguments.verboseEvents && !arguments.shareableOutput {
            log("MOVE  \(format(displacement))")
        }
    case let .triggerEnded(direction, displacement, duration):
        statistics.recordCompletedSequence(direction: direction)
        let endDescription = InputSpikeConsoleOutput.triggerEnded(
            direction: direction.rawValue.uppercased(),
            horizontal: displacement.horizontal,
            vertical: displacement.vertical,
            duration: duration,
            shareableOutput: arguments.shareableOutput
        )
        log(
            endDescription
                + " sequence=\(statistics.completedSequenceCount)/\(arguments.sequenceTarget)"
                + " median-callback="
                + formatMilliseconds(statistics.medianCallbackLatencyMilliseconds)
        )
        print()

        if statistics.completedSequenceCount >= arguments.sequenceTarget {
            finishRun(
                statistics: statistics,
                arguments: arguments,
                completionReason: .targetReached,
                exitCode: EXIT_SUCCESS
            )
        }
    case .eventTapRecovered:
        statistics.recordEventTapRecovery()
        log("WARN  event tap timed out and was re-enabled")
    }
}

signal(SIGINT, SIG_IGN)
let interruptSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
interruptSource.setEventHandler {
    log("Stopped by user; preserving partial evidence.")
    finishRun(
        statistics: statistics,
        arguments: arguments,
        completionReason: .interrupted,
        exitCode: 130
    )
}
interruptSource.resume()

do {
    try monitor.start()
    log("Ready. Hold the trigger, move left or right, then release. Press Control-C to stop.\n")
    RunLoop.main.run()
} catch {
    let message = InputSpikeConsoleOutput.monitorStartFailure(
        errorDescription: String(describing: error),
        shareableOutput: arguments.shareableOutput
    )
    fputs(message, stderr)
    exit(3)
}
