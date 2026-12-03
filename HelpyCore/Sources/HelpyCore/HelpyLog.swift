import os

/// What the tiles and the app do, in the phone's unified log, beside Helpy's own lines
/// (`TaskBridge.log`). Every value is public, so `scripts/phone-log.sh` reads a tap and its
/// failure off a plugged-in phone without a Mac.
public enum HelpyLog {
    public static let taps = Logger(subsystem: "HelpyCore", category: "taps")
    public static let tiles = Logger(subsystem: "HelpyCore", category: "tiles")
    public static let app = Logger(subsystem: "HelpyCore", category: "app")
}
