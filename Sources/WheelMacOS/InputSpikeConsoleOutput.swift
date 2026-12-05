import Foundation

public enum InputSpikeConsoleOutput {
    public static func triggerBegan(
        x: Double,
        y: Double,
        shareableOutput: Bool
    ) -> String {
        guard !shareableOutput else { return "BEGIN" }
        return String(format: "BEGIN x=%.1f y=%.1f", x, y)
    }

    public static func triggerEnded(
        direction: String,
        horizontal: Double,
        vertical: Double,
        duration: Double,
        shareableOutput: Bool
    ) -> String {
        if shareableOutput {
            return String(format: "END   %@ duration=%.3fs", direction, duration)
        }
        return String(
            format: "END   %@ dx=%+.1f dy=%+.1f duration=%.3fs",
            direction,
            horizontal,
            vertical,
            duration
        )
    }

    public static func evidenceJSON(path: String, shareableOutput: Bool) -> String {
        shareableOutput ? "Evidence JSON written." : "Evidence JSON: \(path)"
    }

    public static func jsonWriteFailure(
        errorDescription: String,
        shareableOutput: Bool
    ) -> String {
        shareableOutput
            ? "Unable to write evidence JSON.\n"
            : "Unable to write evidence JSON: \(errorDescription)\n"
    }

    public static func monitorStartFailure(
        errorDescription: String,
        shareableOutput: Bool
    ) -> String {
        shareableOutput
            ? "Unable to start monitor.\n"
            : "Unable to start monitor: \(errorDescription)\n"
    }
}
