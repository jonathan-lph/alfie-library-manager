# Queue and player

## The queue

There is one queue. It always exists, survives relaunch, and lists what is playing and
what comes next.

- **Add** always appends and never takes anything out. An item already queued is skipped,
  and the message says how many were: no list holds an item twice.
- Adding, playing or dragging an item that is part of a selection takes the whole selection,
  in the order the page shows it, groups included.
- Adding a tag adds the items it has now. Later tagging doesn't change the queue.
- **Play now** in the Library replaces the queue with the item, or with the selection it is
  part of, in the page's order. **Play in the queue** jumps to the item and keeps the rest.
- Playing never opens or closes the Queue panel.
- Shuffle is a second order beside the queue's own. Turning it off restores the original,
  with anything added or removed meanwhile. It isn't remembered across launches.
- Each queued item resumes where it was stopped, also after quitting. One played to its end
  starts over.

## Playlists

There is no playlist UI. The catalogue still stores playlists, because
the queue is one, and any saved ones are left untouched.

## The playing screen

- Playing a video opens it, also with Play in the player bar, a shortcut or a media key.
  Playing audio leaves the user where they are. The queue moving on by itself never opens or
  leaves it.
- Leaving it pauses a video; audio plays on.
- Next and Previous keep playing or stay paused.
- The display stays awake while a video plays, not for audio or a paused video.

## Full screen

- It comes only from the player bar's button.
- The player bar lies over the video and shows only while the pointer moves, not for keys.
  It goes after 3 seconds, even with the pointer resting on it: that is where the pointer is
  after clicking Full Screen. An open menu or a drag holds it.
- Nothing of the window shows, so the queue button is off even if the panel was open. The
  panel is as it was after Esc.
- Whatever opens something in the window leaves full screen for it: the queue, the details,
  a tag, Find.

## Subtitles

- A subtitle file added to a video stays with it, not with the queue: Play now replaces the
  queue, and the subtitles would be lost with it.
- A video has one at most. Another replaces it, which is also how a wrong one is undone.
- Showing them is one setting for every video. Adding a file turns it on. Their size is one
  setting too, relative to the video, so they grow with the window.
- Media dropped on a playing video, or on a video's details, is still imported.
- Subtitles dropped on a card in the Library are not linked. The details name the video, so
  the wrong one can't be hit.

## Which keys the player takes

Space, ← and → control playback only while the player has focus and something is loaded,
as in VLC. Otherwise they keep their usual meaning: typing a space, moving the selection.

- Starting playback, or clicking the player bar or the video, gives the player focus.
  Clicking anywhere else takes it away.
- In full screen the player always has the keys, except while text is being edited or a menu
  is open.
- While text is edited, ⌘ with an arrow moves the caret, though it is a shortcut elsewhere.
- Having to click the player again before Space works is the accepted price. The keyboard's
  media keys work regardless, and any action can be given a ⌘ shortcut, which works
  everywhere.
- A shortcut already in use is refused, never reassigned silently.
