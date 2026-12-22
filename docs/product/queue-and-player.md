# Queue and player

## The queue

There is one queue. It always exists, survives relaunch, and lists what is playing and
what comes next.

- **Add** always appends and never takes anything out. An item already queued is skipped,
  and the message says how many were: no list holds an item twice.
- Adding a tag adds the items it has now. Later tagging doesn't change the queue.
- **Play now** in the Library replaces the queue with the item, or with the selection it is
  part of, in the page's order. **Play in the queue** jumps to the item and keeps the rest.
- Playing never opens or closes the Queue panel.
- Shuffle is a second order beside the queue's own. Turning it off restores the original,
  with anything added or removed meanwhile. It isn't remembered across launches.
- Each queued item resumes where it was stopped, also after quitting. One played to its end
  starts over.

## Playlists

There is no playlist UI and none is planned. The catalogue still stores playlists, because
the queue is one, and any saved ones are left untouched.

## The playing screen

- Playing a video opens it. Playing audio leaves the user where they are. The queue moving
  on by itself never opens or leaves it.
- Leaving it pauses a video; audio plays on.
- Full screen comes only from the player bar's button.

## Which keys the player takes

Space, ← and → control playback only while the player has focus and something is loaded,
as in VLC. Otherwise they keep their usual meaning: typing a space, moving the selection.

- Starting playback, or clicking the player bar or the video, gives the player focus.
  Clicking anywhere else takes it away.
- In full screen the player always has the keys, except while text is being edited.
- Having to click the player again before Space works is the accepted price. The keyboard's
  media keys work regardless, and any action can be given a ⌘ shortcut, which works
  everywhere.
- A shortcut already in use is refused, never reassigned silently.
