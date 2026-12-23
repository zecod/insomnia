import XCTest
@testable import Sahar

/// A MacBook used closed on an external display (Insomnia issue #97): a session
/// takes that lid as open.
@MainActor
final class ClosedDisplayModeTests: XCTestCase {
    var h: Harness!

    override func setUp() async throws { h = Harness() }
    override func tearDown() async throws { h.home.destroy() }

    private func atDesk() {
        h.clamshell.closed = true
        h.clamshell.atDesk = true
    }

    func testASessionStartedAtADeskRunsItsCountdown() async throws {
        atDesk()
        let m = h.makeManager()
        await m.start(duration: 3600)
        XCTAssertNotNil(m.session)
        XCTAssertTrue(m.countdownTimerArmed)
        XCTAssertFalse(m.lidTakenAsClosed)
    }

    func testASessionStartedUnderALidWithNoDisplayStaysPaused() async throws {
        h.clamshell.closed = true
        let m = h.makeManager()
        await m.start(duration: 3600)
        XCTAssertFalse(m.countdownTimerArmed)
        XCTAssertTrue(m.lidTakenAsClosed)
    }

    func testARelaunchAtADeskWithNothingToUndoRunsTheCountdown() async throws {
        atDesk()
        let now = h.clock.now
        try h.store.saveSession(Session(startedAt: now.addingTimeInterval(-600), endsAt: now.addingTimeInterval(3600)))
        var st = RuntimeState()
        st.sleepDisabledByUs = true
        try h.store.saveState(st)
        let m = h.makeManager()
        await m.reconcile()
        XCTAssertNotNil(m.session)
        XCTAssertTrue(m.countdownTimerArmed)
        XCTAssertFalse(m.lidTakenAsClosed)
    }

    /// What a close in a bag leaves in the journal: a frozen app, a muted
    /// output and both saved levels.
    private func closedInABag() -> RuntimeState {
        var st = RuntimeState()
        st.sleepDisabledByUs = true
        st.frozenProcesses = [FrozenProcess(pid: 111, startedAt: 5)]
        st.savedAudioOutputs = [SavedAudioOutput(deviceUID: "usb-headset", name: "USB Headset", volume: 0.6, muted: false, saveID: nil)]
        st.savedDisplayBrightness = 0.8
        st.savedKeyboardBrightness = 0.4
        return st
    }

    private func resumedSession(_ st: RuntimeState) throws {
        let now = h.clock.now
        try h.store.saveSession(Session(startedAt: now.addingTimeInterval(-600), endsAt: now.addingTimeInterval(3600)))
        try h.store.saveState(st)
        h.procs.stoppedNow = [111]
        h.audio.connect("usb-headset", name: "USB Headset", volume: 0, muted: true)
    }

    private func assertOnlyTheBrightnessWaits(_ m: SessionManager, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(h.procs.resumed, [[111]], file: file, line: line)
        XCTAssertEqual(h.audio.device("usb-headset")?.muted, false, file: file, line: line)
        XCTAssertEqual(h.display.sets, [], "the panel is still under the lid", file: file, line: line)
        XCTAssertEqual(h.keyboard.sets, [], "the keys are still under the lid", file: file, line: line)
        let st = try XCTUnwrap(try h.store.loadState(), file: file, line: line)
        XCTAssertEqual(st.frozenProcesses, [], file: file, line: line)
        XCTAssertEqual(st.savedAudioOutputs, [], file: file, line: line)
        XCTAssertEqual(st.savedDisplayBrightness, 0.8, file: file, line: line)
        XCTAssertEqual(st.savedKeyboardBrightness, 0.4, file: file, line: line)
        XCTAssertNil(m.lastError, file: file, line: line)
    }

    /// The lid closed in a bag, then a display was plugged in (Insomnia issue #184):
    /// the apps and the sound come back for the Mac in use at a desk. The
    /// built-in panel and keys are still covered, so their levels wait for
    /// the lid itself.
    func testADisplayPluggedIntoAClosedMacUndoesAllButTheBrightness() async throws {
        h.clamshell.closed = true
        try resumedSession(closedInABag())
        let m = h.makeManager()
        await m.reconcile()
        XCTAssertEqual(h.procs.resumed, [], "still closed in a bag")
        XCTAssertTrue(m.lidTakenAsClosed)

        h.clamshell.atDesk = true
        await m.undoLidActions()
        m.resumeCountdown()

        try assertOnlyTheBrightnessWaits(m)
        XCTAssertTrue(m.countdownTimerArmed)

        h.clamshell.closed = false
        await m.undoLidActions()

        XCTAssertEqual(h.display.sets, [0.8])
        XCTAssertEqual(h.keyboard.sets, [0.4])
        let st = try XCTUnwrap(try h.store.loadState())
        XCTAssertNil(st.savedDisplayBrightness)
        XCTAssertNil(st.savedKeyboardBrightness)
    }

    func testARelaunchAtADeskUndoesAllButTheBrightness() async throws {
        atDesk()
        try resumedSession(closedInABag())
        let m = h.makeManager()
        await m.reconcile()
        XCTAssertNotNil(m.session)
        try assertOnlyTheBrightnessWaits(m)
        XCTAssertTrue(m.countdownTimerArmed)
        XCTAssertFalse(m.lidTakenAsClosed)
    }

    /// An output that connects at a desk gets its volume back at once, but
    /// not while the session still takes the lid as closed: the display may
    /// be gone again before the debounce ends.
    func testAnOutputThatConnectsAtADeskIsRestoredOnceTheLidCountsAsOpen() async throws {
        h.clamshell.closed = true
        try resumedSession(closedInABag())
        let m = h.makeManager()
        await m.reconcile()

        h.clamshell.atDesk = true
        await m.outputDevicesChanged()
        XCTAssertEqual(h.audio.device("usb-headset")?.muted, true, "the open has not been delivered yet")

        m.resumeCountdown()
        await m.outputDevicesChanged()
        XCTAssertEqual(h.audio.device("usb-headset")?.muted, false)
        XCTAssertEqual(try h.store.loadState()?.savedAudioOutputs, [])
    }
}
