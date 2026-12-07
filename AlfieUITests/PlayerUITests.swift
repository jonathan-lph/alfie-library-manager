import XCTest

/// The player: video, transport, keyboard focus and shortcuts.
@MainActor
final class PlayerUITests: AlfieUITestCase {
    /// 13. Delta shows a thumbnail and no video in the Library. Playing it opens the Queue panel and fills the
    /// window with the video; Esc returns to the queue list and pauses; the bar's button reopens it.
    func test13_videoPlaysFullScreen() {
        launch(tagged: false)
        let thumb = element("thumb-Delta")
        waitFor(thumb)
        waitFor(label: "artwork", of: thumb)
        XCTAssertFalse(element("video-surface").exists)
        play("Delta")
        waitFor(nowPlaying: "Delta")
        waitFor(element("video-screen"))
        waitFor(element("video-surface"))
        XCTAssertFalse(element("rail").exists)
        press(.escape)
        waitFor(element("queue-list"))
        XCTAssertFalse(element("video-surface").exists)
        // Leaving the video pauses it.
        waitFor(label: "Play", of: playPause())
        element("player-full-screen").click()
        waitFor(element("video-surface"))
    }

    /// 14. Transport: Next advances, Pause toggles, the last item ends with the queue intact.
    func test14_transport() {
        launch()
        addTagToQueue("Chill")
        waitFor(queueCount: 2)
        showLibrary()
        play("Alpha")
        waitFor(nowPlaying: "Alpha")
        element("player-next").click()
        waitFor(nowPlaying: "Bravo")
        waitFor(label: "Pause", of: playPause())
        playPause().click()
        waitFor(label: "Play", of: playPause())
        playPause().click()
        waitFor(label: "Pause", of: playPause())
        // Clicking the progress line seeks; near its end the last item finishes.
        element("player-progress").coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).click()
        waitFor(nowPlaying: "Not Playing")
        waitFor(queueCount: 2)
    }

    /// 32. The player bar (page 3): shuffle and repeat show their state, mute toggles, rewind and
    /// fast-forward are there, the queue button opens and closes the Queue panel on any page, and the
    /// thumbnail of a playing video opens the playing screen.
    func test32_playerBarButtons() {
        launch(tagged: false)
        for id in ["player-rewind", "player-previous", "player-play-pause", "player-next", "player-fast-forward",
                   "player-progress", "player-volume", "player-full-screen"] {
            XCTAssertTrue(element(id).exists, "\(id) is on the bar")
        }

        let shuffle = element("player-shuffle")
        XCTAssertFalse(shuffle.isSelected)
        shuffle.click()
        waitUntil("shuffle shows it is on") { shuffle.isSelected }
        shuffle.click()
        waitUntil("shuffle shows it is off") { !shuffle.isSelected }

        let repeatButton = element("player-repeat")
        repeatButton.click()
        waitFor(label: "Repeat: All", of: repeatButton)
        XCTAssertTrue(repeatButton.isSelected)
        repeatButton.click()
        waitFor(label: "Repeat: One", of: repeatButton)
        repeatButton.click()
        waitFor(label: "Repeat: Off", of: repeatButton)
        XCTAssertFalse(repeatButton.isSelected)

        // UI tests start muted at volume 0; Mute and Unmute swap.
        let mute = element("player-mute")
        let before = mute.label
        mute.click()
        waitUntil("mute toggles") { mute.label != before }

        showTags()
        queueButton.click()
        waitFor(element("queue-list"))
        XCTAssertTrue(queueButton.isSelected)
        queueButton.click()
        waitUntil("the Queue panel closes") { !element("queue-list").exists }
        showLibrary()

        startPlaying("Delta")
        waitFor(element("video-screen"))
        press(.escape)
        waitUntil("the video screen closes") { !element("video-screen").exists }
        element("player-thumbnail").click()
        waitFor(element("video-screen"))
    }

    /// 16. Click Alpha's thumbnail (player takes focus): Space pauses and resumes; → moves elapsed time
    /// forward about 10 s; ← moves it back; ← near the start stops at 0:00 on the same item.
    func test16_spaceAndArrowsControlTheFocusedPlayer() {
        launch()
        startPlaying("Alpha")
        press(.space)
        waitFor(label: "Play", of: playPause())
        press(.space)
        waitFor(label: "Pause", of: playPause())

        let before = elapsedSeconds()
        press(.rightArrow)
        waitUntil("→ seeks forward about 10 s") { (9...13).contains(elapsedSeconds() - before) }
        let forward = elapsedSeconds()
        press(.leftArrow)
        waitUntil("← seeks back about 10 s") { (7...11).contains(forward - elapsedSeconds()) }
        press(.leftArrow)
        press(.leftArrow)
        waitUntil("← near the start stops at 0:00") { elapsedSeconds() <= 1 }
        waitFor(nowPlaying: "Alpha")
    }

    /// 17. With Alpha playing, click Bravo's caption (focus leaves the player): Space does not pause, and →
    /// moves the grid selection instead of seeking. Click the player bar: Space pauses again.
    func test17_clickingElsewhereReturnsKeysToTheGrid() {
        launch()
        startPlaying("Alpha")
        showLibrary()
        select("Bravo")
        press(.space)
        expectNoChange(to: "Play", of: playPause(), "Space must not pause while the grid has the keys")
        let elapsed = elapsedSeconds()
        press(.rightArrow)
        waitUntil("→ selects the next card") { element("card-Charlie").isSelected }
        XCTAssertLessThan(elapsedSeconds() - elapsed, 5)

        nowPlaying.click()
        press(.space)
        waitFor(label: "Play", of: playPause())
    }

    /// 18. With Alpha playing, click the search field and type "a b": the field contains "a b" and playback
    /// did not pause.
    func test18_typingInSearchDoesNotControlPlayback() {
        launch()
        startPlaying("Alpha")
        let field = app.windows.firstMatch.searchFields.firstMatch
        field.click()
        field.typeText("a b")
        waitFor(label: "a b", of: field)
        XCTAssertEqual(playPause().label, "Pause")
        waitFor(nowPlaying: "Alpha")
    }

    /// 19. Rebind Play / Pause to K: with the player focused, K toggles playback and Space no longer does.
    /// Assigning K to a second action is refused with a conflict message. Restore Defaults brings Space back.
    func test19_rebindingAShortcut() {
        launch()
        openKeyboardSettings()
        settings("shortcut-playPause").click()
        app.typeKey("k", modifierFlags: [])
        waitFor(label: "K", of: settings("shortcut-playPause"))
        closeSettings()

        startPlaying("Alpha")
        app.typeKey("k", modifierFlags: [])
        waitFor(label: "Play", of: playPause())
        press(.space)
        expectNoChange(to: "Pause", of: playPause(), "Space no longer toggles playback")
        app.typeKey("k", modifierFlags: [])
        waitFor(label: "Pause", of: playPause())

        openKeyboardSettings()
        settings("shortcut-mute").click()
        app.typeKey("k", modifierFlags: [])
        XCTAssertTrue(settings("shortcut-conflict").waitForExistence(timeout: 5))
        let conflict = settings("shortcut-conflict")
        let message = conflict.label + ((conflict.value as? String) ?? "")
        XCTAssertTrue(message.contains("Play / Pause"), "conflict message was “\(message)”")
        waitFor(label: "None", of: settings("shortcut-mute"))
        settings("restore-defaults").click()
        waitFor(label: "Space", of: settings("shortcut-playPause"))
        closeSettings()

        nowPlaying.click()
        press(.space)
        waitFor(label: "Play", of: playPause())
    }

    /// 27. In the video screen the keys stay with the player wherever the user clicks: on the bar's title,
    /// after Tab, and on the video.
    func test27_videoScreenKeysWorkAfterClickingAnywhere() {
        launch(tagged: false)
        startPlaying("Delta")
        waitFor(element("video-screen"))
        nowPlaying.click()
        press(.tab)
        let before = elapsedSeconds()
        press(.rightArrow)
        waitUntil("→ seeks forward after Tab") { elapsedSeconds() - before >= 8 }
        element("video-surface").click()
        press(.space)
        waitFor(label: "Play", of: playPause())
        element("player-elapsed").click()
        press(.space)
        waitFor(label: "Pause", of: playPause())
    }
}
