import XCTest

/// The player: video, transport, keyboard focus and shortcuts.
@MainActor
final class PlayerUITests: AlfieUITestCase {
    /// 13. Delta shows a thumbnail and no video in the Library. Playing it shows the playing screen in the
    /// content area, with the rail and top bar, Library still lit and no Queue panel opened (D7, D20). The
    /// bar's button makes it full screen; Esc returns to the playing screen still playing. Leaving it with
    /// the rail pauses the video.
    func test13_videoPlaysOnThePlayingScreen() {
        launch(tagged: false)
        let thumb = element("card-thumb-Delta")
        waitFor(thumb)
        waitFor(label: "artwork", of: thumb)
        XCTAssertFalse(element("video-surface").exists)
        play("Delta")
        waitFor(nowPlaying: "Delta")
        waitFor(element("playing-screen"))
        waitFor(element("video-surface"))
        XCTAssertTrue(element("rail").exists)
        XCTAssertTrue(element("rail-library").isSelected)
        XCTAssertFalse(element("video-screen").exists, "Play does not go full screen")
        XCTAssertFalse(element("right-panel").exists, "Play does not open the Queue panel")
        XCTAssertFalse(element("library-page").exists, "the page under the playing screen is hidden")

        element("player-full-screen").click()
        waitFor(element("video-screen"))
        waitUntil("the rail is hidden") { !element("rail").exists }
        press(.escape)
        waitUntil("full screen ends") { !element("video-screen").exists }
        waitFor(element("playing-screen"))
        waitFor(label: "Pause", of: playPause())

        element("rail-library").click()
        waitFor(element("library-page"))
        XCTAssertFalse(element("playing-screen").exists)
        // Leaving the video pauses it.
        waitFor(label: "Play", of: playPause())
    }

    /// 40. Audio plays where the user is; the bar's thumbnail opens the playing screen with its artwork. The
    /// Queue panel opens and closes there without leaving it. Back (⌘[; the design draws no button) returns to
    /// the page, and audio plays on.
    func test40_audioStaysAndTheThumbnailOpensThePlayingScreen() {
        launch()
        startPlaying("Alpha")
        XCTAssertTrue(element("library-page").exists)
        XCTAssertFalse(element("playing-screen").exists)

        element("player-thumbnail").click()
        waitFor(element("playing-screen"))
        waitFor(element("playing-artwork"))
        queueButton.click()
        waitFor(element("queue-list"))
        element("panel-close").click()
        waitUntil("the Queue panel closes") { !element("right-panel").exists }
        XCTAssertTrue(element("playing-screen").exists, "closing the Queue panel stays on the playing screen")

        app.typeKey("[", modifierFlags: .command)
        waitFor(element("library-page"))
        XCTAssertFalse(element("playing-screen").exists)
        waitFor(label: "Pause", of: playPause())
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
    /// thumbnail opens the playing screen again after leaving it.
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
        waitFor(element("playing-screen"))
        showLibrary()
        XCTAssertFalse(element("playing-screen").exists)
        element("player-thumbnail").click()
        waitFor(element("playing-screen"))
        waitFor(element("video-surface"))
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
        let field = searchField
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

    /// 27. In full screen the keys stay with the player wherever the user clicks: on the bar's title, after
    /// Tab, and on the video.
    func test27_fullScreenKeysWorkAfterClickingAnywhere() {
        launch(tagged: false)
        startPlaying("Delta")
        waitFor(element("playing-screen"))
        element("player-full-screen").click()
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
