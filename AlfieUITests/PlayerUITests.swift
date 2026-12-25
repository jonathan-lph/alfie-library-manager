import XCTest

/// The player: video, transport, keyboard focus and shortcuts.
@MainActor
final class PlayerUITests: AlfieUITestCase {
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

        // The back arrow leaves it, like the rail; leaving the video pauses it.
        element("playing-back").click()
        waitFor(element("library-page"))
        XCTAssertFalse(element("playing-screen").exists)
        waitFor(label: "Play", of: playPause())
    }

    func test47_theQueuePanelAroundFullScreen() {
        launch(tagged: false)
        startPlaying("Delta")
        waitFor(element("playing-screen"))
        enterFullScreen()
        press(.escape)
        waitUntil("full screen ends") { !element("video-screen").exists }
        XCTAssertFalse(element("queue-list").exists, "it was closed before")

        enterFullScreen()
        showFullScreenBar()
        queueButton.click()
        waitUntil("the queue button ends full screen") { !element("video-screen").exists }
        waitFor(element("playing-screen"))
        waitFor(element("queue-list"))
        XCTAssertTrue(queueButton.isSelected)

        enterFullScreen()
        showFullScreenBar()
        XCTAssertFalse(queueButton.isSelected, "the panel does not show in full screen")
        press(.escape)
        waitUntil("full screen ends") { !element("video-screen").exists }
        waitFor(element("queue-list"))
    }

    func test65_theFullScreenPlayerBarShowsWhileThePointerMoves() {
        launch(tagged: false)
        startPlaying("Delta")
        waitFor(element("playing-screen"))
        enterFullScreen()
        waitFor(queueButton)
        waitUntil("the bar goes once the pointer is still", timeout: 8) { !queueButton.exists }
        press(.space)
        XCTAssertFalse(queueButton.waitForExistence(timeout: 1), "a key does not bring it back")
        showFullScreenBar()
        waitFor(label: "Play", of: playPause())
        waitUntil("it goes again", timeout: 8) { !queueButton.exists }

        showFullScreenBar()
        element("player-subtitles").click()
        waitFor(anywhere("menu-item-Add subtitles…"))
        sleep(4)
        XCTAssertTrue(queueButton.exists, "the bar stays while its menu is open")
        press(.escape)
        waitUntil("the menu closes") { !anywhere("menu-item-Add subtitles…").exists }
        XCTAssertTrue(element("video-screen").exists, "Esc closes only the menu")

        app.typeKey("f", modifierFlags: .command)
        waitUntil("Find leaves full screen for the search field") { !element("video-screen").exists }
        app.typeText("a")
        waitFor(label: "a", of: searchField)
    }

    func test66_theLibraryUnderAVideoTakesNoClicks() {
        launch(tagged: false)
        waitFor(card("Alpha"))
        let window = app.windows.firstMatch
        let hidden = element("card-thumb-Alpha").frame
        startPlaying("Delta")
        waitFor(element("playing-screen"))
        let point = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: hidden.midX - window.frame.minX, dy: hidden.midY - window.frame.minY))
        XCUIElement.perform(withKeyModifiers: .command) { point.click() }
        point.rightClick()
        usleep(500_000)
        XCTAssertFalse(element("tag-panel").exists)
        XCTAssertFalse(anywhere("menu-panel").exists)

        element("playing-back").click()
        waitFor(element("library-page"))
        waitFor(label: "Play", of: playPause())
        playPause().click()
        waitFor(element("playing-screen"))
    }

    func test67_commandArrowsStayWithTheTextBeingTyped() {
        launch()
        buildFourItemQueue()
        openQueuePanel()
        queueRowButton("play", of: "Alpha").click()
        waitFor(nowPlaying: "Alpha")
        searchField.click()
        searchField.typeText("bc")
        press(.leftArrow, .command)
        app.typeText("a")
        waitFor(label: "abc", of: searchField)
        XCTAssertFalse(nowPlaying.label == "Bravo" || nowPlaying.value as? String == "Bravo")
    }

    func test40_audioStaysAndTheThumbnailOpensThePlayingScreen() {
        launch()
        startPlaying("Alpha")
        XCTAssertTrue(element("library-page").exists)
        XCTAssertFalse(element("playing-screen").exists)

        element("player-thumbnail").click()
        waitFor(element("playing-screen"))
        waitFor(element("playing-artwork"))
        // With the playing item's details beside it.
        waitFor(label: "Alpha", of: element("panel-title"))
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

    func test48_detailsFromThePlayerBarFollowThePlayingItem() {
        launch()
        buildFourItemQueue()
        openQueuePanel()
        queueRowButton("play", of: "Bravo").click()
        waitFor(nowPlaying: "Bravo")
        element("player-thumbnail").click()
        waitFor(label: "Bravo", of: element("panel-title"))
        element("player-next").click()
        waitFor(nowPlaying: "Charlie")
        waitFor(label: "Charlie", of: element("panel-title"))

        // Charlie ends while a tag is being typed: the panel waits, and the tag goes to Charlie.
        element("player-progress").coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).click()
        let field = element("panel-add-Mood")
        field.click()
        field.typeText("Chill")
        waitFor(label: "Delta", of: nowPlaying, timeout: 20)
        XCTAssertEqual(panelTitle, "Charlie")
        field.typeText("\r")
        waitFor(label: "Delta", of: element("panel-title"))
        XCTAssertFalse(chip("Chill").exists, "Delta is not tagged")

        // Back on the Library the selection stays put.
        element("playing-back").click()
        waitFor(card("Charlie"), labelContains: "Chill")
        XCTAssertTrue(card("Delta").isSelected)
        element("player-previous").click()
        waitFor(nowPlaying: "Charlie")
        expectNoChange(to: "Charlie", of: element("panel-title"), "the Library's selection does not move by itself")
    }

    /// Quitting while an item plays keeps its place: after a relaunch, Play goes on from there.
    func test49_quittingWhilePlayingKeepsThePlace() {
        launch(scenario: nil, store: "new")
        waitFor(itemCount: 4)
        startPlaying("Alpha")
        element("player-progress").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        waitUntil("Alpha plays on from the middle") { elapsedSeconds() >= 15 }
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))

        launch(scenario: nil, store: "keep")
        waitFor(queueCount: 1)
        playPause().click()
        waitFor(nowPlaying: "Alpha")
        waitUntil("Alpha resumes", timeout: 2) { elapsedSeconds() >= 15 }
    }

    /// A video that cannot be opened says so and playback moves on, or stops when it is alone, rather than
    /// showing Pause for ever.
    func test50_aFileThatCannotBePlayedSaysSoAndStops() {
        launch(scenario: "broken")
        waitFor(itemCount: 5)
        play("Broken")
        waitFor(label: "“Broken.mp4” could not be played.", of: element("toast-message"))
        XCTAssertLessThan(element("toast").frame.minX - app.windows.firstMatch.frame.minX, 100, "bottom left")
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "Message"
        shot.lifetime = .keepAlways
        add(shot)
        element("toast-dismiss").click()
        waitUntil("the message goes before its time is up", timeout: 2) { !element("toast").exists }
        waitFor(nowPlaying: "Not Playing")
        waitFor(label: "Play", of: playPause())
    }

    private var panelTitle: String {
        let title = element("panel-title")
        return (title.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? title.label
    }

    func test14_transport() {
        launch()
        addTagToQueue("Chill")
        waitFor(queueCount: 2)
        openQueuePanel()
        queueRowButton("play", of: "Alpha").click()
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

    /// Focus is outlined only while Keyboard navigation is on.
    func test58_focusIsOutlinedOnlyWithKeyboardNavigation() throws {
        for isOn in [false, true] {
            launch(scenario: "tagged", keyboardNavigation: isOn)
            waitFor(itemCount: 4)
            let bar = element("player-bar"), search = searchField
            XCTAssertFalse(try isOutlined(bar), "nothing plays")
            startPlaying("Alpha")
            XCTAssertEqual(try isOutlined(bar), isOn, "the player has the focus, Keyboard navigation: \(isOn)")
            search.click()
            XCTAssertFalse(try isOutlined(bar), "the search field has the focus")
            // The identifier is on the text: the field starts about 35 points left of it, before the icon.
            XCTAssertEqual(try isOutlined(search, at: -39 ... -30), isOn, "search, Keyboard navigation: \(isOn)")
            app.terminate()
        }
    }

    /// Whether a white line runs down the window at `offsets` from the left of `element`.
    private func isOutlined(_ element: XCUIElement, at offsets: ClosedRange<CGFloat> = 0...3) throws -> Bool {
        let window = app.windows.firstMatch
        let image = try XCTUnwrap(window.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let bitmap = NSBitmapImageRep(cgImage: image)
        let scale = CGFloat(bitmap.pixelsWide) / window.frame.width
        let frame = element.frame.offsetBy(dx: -window.frame.minX, dy: -window.frame.minY)
        let columns = Int((frame.minX + offsets.lowerBound) * scale)...Int((frame.minX + offsets.upperBound) * scale)
        let rows = [0.35, 0.5, 0.65].map { Int((frame.minY + frame.height * $0) * scale) }
        return columns.contains { x in
            rows.allSatisfy { y in
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                return min(color.redComponent, color.greenComponent, color.blueComponent) > 0.85
            }
        }
    }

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

    func test27_fullScreenKeysWorkAfterClickingAnywhere() {
        launch(tagged: false)
        startPlaying("Delta")
        waitFor(element("playing-screen"))
        enterFullScreen()
        showFullScreenBar()
        nowPlaying.click()
        press(.tab)
        let before = elapsedSeconds()
        press(.rightArrow)
        waitUntil("→ seeks forward after Tab", timeout: 2) { elapsedSeconds() - before >= 8 }
        element("video-surface").click()
        press(.space)
        showFullScreenBar()
        waitFor(label: "Play", of: playPause())
        element("player-elapsed").click()
        press(.space)
        showFullScreenBar()
        waitFor(label: "Pause", of: playPause())
    }

    /// Subtitles linked to a video show on both screens, hide, and go when removed.
    func test53_linkedSubtitlesShowHideAndAreRemoved() {
        launch(scenario: "subtitled")
        waitFor(itemCount: 4)
        XCTAssertFalse(element("player-subtitles").isEnabled, "nothing is playing")
        startPlaying("Delta")
        let subtitles = element("video-subtitles")
        waitFor(value: "Hello from Delta", of: subtitles)
        playPause().click()

        element("player-full-screen").click()
        waitFor(element("video-screen"))
        waitFor(value: "Hello from Delta", of: subtitles)
        press(.escape)
        waitUntil("full screen ends") { !element("video-screen").exists }

        // Seeking while paused changes the text.
        element("player-progress").coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).click()
        waitFor(value: "Later on", of: subtitles)

        chooseSubtitles("Show subtitles")
        waitUntil("the subtitles hide") { !subtitles.exists }
        chooseSubtitles("Show subtitles")
        waitFor(value: "Later on", of: subtitles)
        element("player-thumbnail").click()
        let details = element("panel-metadata")
        waitFor(details.staticTexts.matching(NSPredicate(format: "value ENDSWITH '/Delta.srt'")).firstMatch)
        waitFor(element("panel-show-subtitles-in-finder"))

        chooseSubtitles("Remove subtitles")
        waitUntil("the subtitles go") { !subtitles.exists }
        waitFor(element("panel-add-subtitles"))
        XCTAssertFalse(element("panel-show-subtitles-in-finder").exists)
        element("player-subtitles").click()
        waitFor(anywhere("menu-item-Add subtitles…"))
        XCTAssertFalse(anywhere("menu-item-Remove subtitles").exists)
    }

    /// + (or the = key) and - change the size of the subtitles, in the window and in full screen.
    func test59_plusAndMinusResizeSubtitles() {
        launch(scenario: "subtitled")
        waitFor(itemCount: 4)
        startPlaying("Delta")
        let subtitles = element("video-subtitles")
        waitFor(value: "Hello from Delta", of: subtitles)
        // Paused, so the line stays.
        playPause().click()
        let normal = subtitles.frame.height

        app.typeKey("=", modifierFlags: [])
        waitUntil("= makes them larger") { subtitles.frame.height > normal + 1 }
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "Larger subtitles"
        shot.lifetime = .keepAlways
        add(shot)
        app.typeKey("-", modifierFlags: [])
        waitUntil("- brings them back") { abs(subtitles.frame.height - normal) < 1 }
        app.typeKey("-", modifierFlags: [])
        waitUntil("- makes them smaller") { subtitles.frame.height < normal - 1 }
        let small = subtitles.frame.height
        app.typeKey("+", modifierFlags: .shift)
        waitUntil("+ makes them larger") { subtitles.frame.height > small + 1 }

        element("player-full-screen").click()
        waitFor(element("video-screen"))
        waitFor(value: "Hello from Delta", of: subtitles)
        let fullScreen = subtitles.frame.height
        app.typeKey("=", modifierFlags: [])
        waitUntil("= makes them larger in full screen") { subtitles.frame.height > fullScreen + 1 }
    }

    /// "Replace" is offered only while the playing video has subtitles, in the menu bar as in the player bar.
    func test54_theMenusOfferAddOrReplaceForThePlayingVideo() {
        launch(scenario: "subtitled")
        waitFor(itemCount: 4)
        expectSubtitleMenus(replace: false, "nothing plays")
        startPlaying("Delta")
        waitFor(element("video-subtitles"))
        expectSubtitleMenus(replace: true, "Delta has subtitles")
        chooseSubtitles("Remove subtitles")
        waitUntil("the subtitles go") { !element("video-subtitles").exists }
        expectSubtitleMenus(replace: false, "they were removed")
    }

    /// The details panel adds and removes the subtitles of a video that isn't playing.
    func test55_theDetailsPanelRemovesAndAddsSubtitles() throws {
        launch(scenario: "subtitled")
        waitFor(itemCount: 4)
        select("Alpha")
        waitFor(element("panel-metadata"))
        XCTAssertFalse(element("panel-add-subtitles").exists, "audio has no subtitles")

        select("Delta")
        let path = element("panel-metadata").staticTexts.matching(NSPredicate(format: "value ENDSWITH '/Delta.srt'")).firstMatch
        waitFor(path)
        let file = try XCTUnwrap(path.value as? String)
        XCTAssertFalse(element("panel-add-subtitles").exists)
        element("panel-remove-subtitles").click()
        let add = element("panel-add-subtitles")
        waitFor(add)
        XCTAssertFalse(path.exists)

        add.click()
        waitFor(app.sheets.firstMatch)
        app.typeKey("g", modifierFlags: [.command, .shift])
        let field = app.sheets.sheets.textFields.firstMatch
        waitFor(field)
        field.typeText(file)
        press(.return)
        waitUntil("the folder dialog closes") { !field.exists }
        press(.return)
        waitFor(path)
        waitFor(element("panel-remove-subtitles"))
        startPlaying("Delta")
        waitFor(value: "Hello from Delta", of: element("video-subtitles"))
    }

    /// A subtitle file dragged from Finder onto a video's details is linked to that video.
    func test56_subtitlesDroppedOnTheDetailsPanelAreLinked() {
        launch(scenario: "subtitled")
        waitFor(itemCount: 4)
        select("Delta")
        element("panel-remove-subtitles").click()
        waitFor(element("panel-add-subtitles"))

        // The subtitle file is beside the video. Never activate Finder: that raises all its windows, and the
        // file could land in one of them.
        element("panel-show-in-finder").click()
        let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
        let window = finder.windows.containing(NSPredicate(format: "value == 'Delta.srt'")).firstMatch
        waitFor(window)
        addTeardownBlock { @MainActor in window.buttons[XCUIIdentifierCloseWindow].click() }
        let file = window.descendants(matching: .any).matching(NSPredicate(format: "value == 'Delta.srt'")).firstMatch

        let panel = element("tag-panel")
        let offsets = [0.1, 0.3, 0.5, 0.7, 0.9].flatMap { x in [0.1, 0.5, 0.9].map { CGVector(dx: x, dy: $0) } }
        let target = offsets.map(panel.coordinate(withNormalizedOffset:)).first {
            !window.frame.insetBy(dx: -20, dy: -20).contains($0.screenPoint)
        }
        guard let target else { return XCTFail("Finder covers the panel") }
        file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.6, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.8)
        waitFor(element("panel-remove-subtitles"))
        waitFor(element("toast-message"))
    }

    private func expectSubtitleMenus(replace: Bool, _ state: String, file: StaticString = #filePath, line: UInt = #line) {
        let bar = app.menuBars.firstMatch
        bar.menuBarItems["Playback"].click()
        waitFor(bar.menuItems["Remove Subtitles"], file: file, line: line)
        XCTAssertEqual(bar.menuItems["Replace Subtitles…"].exists, replace, "menu bar, Replace: \(state)", file: file, line: line)
        XCTAssertEqual(bar.menuItems["Add Subtitles…"].exists, !replace, "menu bar, Add: \(state)", file: file, line: line)
        press(.escape)
        guard element("player-subtitles").isEnabled else { return }
        element("player-subtitles").click()
        waitFor(anywhere("menu-item-\(replace ? "Replace" : "Add") subtitles…"), file: file, line: line)
        press(.escape)
    }

    private func chooseSubtitles(_ title: String) {
        element("player-subtitles").click()
        let row = anywhere("menu-item-\(title)")
        waitFor(row)
        row.click()
    }
}
