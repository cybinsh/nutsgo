import Foundation

func assertTrue(_ condition: Bool, _ message: String, file: String = #file, line: Int = #line) {
    if !condition {
        fputs("FAIL [\(file):\(line)] \(message)\n", stderr)
        exit(1)
    }
}

func testFormattingAndPresets() {
    assertTrue(CountdownTimerEngine.formattedClock(remaining: 0) == "00:00", "Zero formats as 00:00")
    assertTrue(CountdownTimerEngine.formattedClock(remaining: 0.2) == "00:01", "Sub-second rounds up to 00:01")
    assertTrue(CountdownTimerEngine.formattedClock(remaining: 30) == "00:30", "30s formats as 00:30")
    assertTrue(CountdownTimerEngine.formattedClock(remaining: 90) == "01:30", "90s formats as 01:30")
    assertTrue(CountdownTimerEngine.formattedClock(remaining: 3661) == "1:01:01", "Over 1 hour includes hours")

    assertTrue(CountdownTimerEngine.presetLabel(seconds: 30) == "30s", "30s label")
    assertTrue(CountdownTimerEngine.presetLabel(seconds: 90) == "90s", "90s label")
    assertTrue(CountdownTimerEngine.presetLabel(seconds: 1200) == "20m", "20m label")
}

func testUrgencyAndProgress() {
    assertTrue(CountdownTimerEngine.urgency(remaining: 25, total: 30) == .normal, "25/30 is normal")
    assertTrue(CountdownTimerEngine.urgency(remaining: 9, total: 30) == .warning, "9/30 is warning")
    assertTrue(CountdownTimerEngine.urgency(remaining: 5, total: 30) == .critical, "5/30 is critical")
    assertTrue(CountdownTimerEngine.urgency(remaining: 0, total: 30) == .expired, "0/30 is expired")

    assertTrue(abs(CountdownTimerEngine.progress(remaining: 15, total: 30) - 0.5) < 0.0001, "15/30 progress is 0.5")
    assertTrue(CountdownTimerEngine.progress(remaining: 45, total: 30) == 1.0, "Progress clamps upper bound at 1.0")
    assertTrue(CountdownTimerEngine.progress(remaining: -5, total: 30) == 0.0, "Progress clamps lower bound at 0.0")

    let start = Date(timeIntervalSince1970: 1_000)
    let end = start.addingTimeInterval(30)
    assertTrue(CountdownTimerEngine.remainingSeconds(until: end, now: start.addingTimeInterval(12)) == 18, "Anchor remaining exact")
    assertTrue(CountdownTimerEngine.remainingSeconds(until: end, now: start.addingTimeInterval(40)) == 0, "Past end clamps to 0")

    assertTrue(CountdownTimerEngine.clampedDuration(1, for: .shotClock) == 5, "Shot clock min clamp 5s")
    assertTrue(CountdownTimerEngine.clampedDuration(999, for: .shotClock) == 300, "Shot clock max clamp 5m")
}

@main
struct CountdownTimerTestsMain {
    static func main() {
        testFormattingAndPresets()
        testUrgencyAndProgress()
        print("All CountdownTimer tests passed!")
    }
}
