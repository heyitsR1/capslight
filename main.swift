// capslight: Caps Lock light = "something in T3 Code needs you".
// Three blinks, then on: a run finished or failed, or a thread is waiting for an answer/approval.
// Clears when T3 Code comes to the front. Only reads T3's database; never writes to it.
import AppKit
import IOKit.hidsystem
import SQLite3

setvbuf(stdout, nil, _IOLBF, 0)
let env = ProcessInfo.processInfo.environment
let dbPath = env["CAPSLIGHT_DB"] ?? NSHomeDirectory() + "/.t3/userdata/statev2.sqlite"
let label = "io.github.heyitsr1.capslight"
let t3Bundle = env["CAPSLIGHT_APP"] ?? "com.t3tools.t3code"
func log(_ s: String) { print("\(ISO8601DateFormatter().string(from: Date())) \(s)") }

// MARK: light
// Private IOKit call that sets the LED through the HID event system. It needs no permission.
// (Opening the keyboard device would need Input Monitoring; hidutil's HIDCapsLockLED lights nothing.)
typealias SetElement = @convention(c) (IOHIDServiceClient, UInt32, UInt32, Int) -> Int32
let setElement = dlsym(dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW), "IOHIDServiceClientSetElementValue")
    .map { unsafeBitCast($0, to: SetElement.self) }
let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)

func setLight(_ on: Bool) -> Bool {
    var ok = false
    if let setElement {
        for k in IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        where IOHIDServiceClientConformsTo(k, 1, 6) != 0 { _ = setElement(k, 8, 2, on ? 1 : 0); ok = true }
    }
    return ok
}
/// Off = whatever Caps Lock really is, in case another keyboard uses it.
func restoreLight() { _ = setLight(CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)) }

// MARK: database
func rows(_ db: OpaquePointer?, _ sql: String, _ args: [String] = []) -> [[String]]? {
    var st: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return nil }
    defer { sqlite3_finalize(st) }
    let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    for (i, a) in args.enumerated() { sqlite3_bind_text(st, Int32(i + 1), a, -1, transient) }
    var out: [[String]] = []
    while true {
        switch sqlite3_step(st) {
        case SQLITE_ROW:
            out.append((0..<sqlite3_column_count(st)).map { c in
                sqlite3_column_text(st, c).map { String(cString: $0) } ?? "" })
        case SQLITE_DONE: return out
        default: return nil
        }
    }
}

let P = "orchestration_v2_projection"
var primed = false, active = Set<String>(), pending = Set<String>(), maxRow = 0
var step: Int? = nil  // half-seconds since the alert began; nil = no alert
var testUntil = Date.distantPast, dbFailing = false, lightFailing = false

/// Compares T3's run list with the previous look and returns true if something new needs you.
func poll() -> Bool? {
    var db: OpaquePointer?
    defer { sqlite3_close(db) }
    guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
    sqlite3_busy_timeout(db, 500)
    guard let act = rows(db, "select run_id from \(P)_runs where status in ('queued','preparing','starting','running','waiting')"),
          let top = rows(db, "select coalesce(max(rowid),0) from \(P)_runs"),
          let fresh = rows(db, "select run_id from \(P)_runs where rowid > \(maxRow)" + (primed ? "" : " limit 0")),
          let pend = rows(db, "select runtime_request_id from \(P)_runtime_requests where status='pending'")
    else { return nil }
    let nowActive = Set(act.map { $0[0] }), nowPending = Set(pend.map { $0[0] })
    var result = false
    if primed {
        for id in active.union(fresh.map { $0[0] }).subtracting(nowActive) {
            // Skip sub-agents: their parent thread reports for them. Threads already on their next run,
            // and runs you stopped yourself, stay quiet.
            guard let r = rows(db, """
                select r.status, t.title from \(P)_runs r join \(P)_threads t using(thread_id)
                where r.run_id=?1 and coalesce(json_extract(t.payload_json,'$.lineage.relationshipToParent'),'')<>'subagent'
                and not exists (select 1 from \(P)_runs n where n.thread_id=r.thread_id
                    and n.status in ('queued','preparing','starting','running'))
                """, [id])?.first else { continue }
            log("run \(r[0]): \(r[1])")
            if r[0] == "completed" || r[0] == "failed" { result = true }
        }
        if !nowPending.subtracting(pending).isEmpty { log("waiting for your answer"); result = true }
    }
    active = nowActive; pending = nowPending; maxRow = Int(top[0][0]) ?? 0; primed = true
    return result
}

func light(_ on: Bool) {
    let ok = setLight(on)
    if ok == lightFailing { log(ok ? "light works" : "cannot set the light (no keyboard?)") }
    lightFailing = !ok
}

if CommandLine.arguments.contains("test") {  // asks the running helper to show the pattern for 8 seconds
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    p.arguments = ["kill", "USR1", "gui/\(getuid())/\(label)"]
    try! p.run(); p.waitUntilExit(); exit(p.terminationStatus)
}

for s in [SIGTERM, SIGINT] { signal(s) { _ in restoreLight(); exit(0) } }
signal(SIGUSR1, SIG_IGN)
let usr1 = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
usr1.setEventHandler { log("test"); step = 0; testUntil = Date() + 8 }
usr1.resume()

var tick = 0
let timer = Timer(timeInterval: 0.5, repeats: true) { _ in
    tick += 1
    if tick % 4 == 1 {
        let new = poll()
        if (new == nil) != dbFailing { dbFailing.toggle(); log(dbFailing ? "cannot read T3's database" : "database readable again") }
        if new == true { step = 0; log("light on") }
    }
    guard let n = step else { return }
    let testing = testUntil > Date()
    let testOver = !testing && testUntil != .distantPast
    if testOver { testUntil = .distantPast }
    if testOver || (!testing && NSWorkspace.shared.frontmostApplication?.bundleIdentifier == t3Bundle) {
        step = nil; restoreLight(); log("light off"); return
    }
    if n < 6 { light(n % 2 == 0) } else if n % 4 == 2 { light(true) }  // 3 blinks, then on (repeated, e.g. after sleep)
    step = n + 1
}
RunLoop.main.add(timer, forMode: .common)
log("started")
RunLoop.main.run()
