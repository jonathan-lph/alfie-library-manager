# Playback

`QueueService` owns the saved queue, `PlaybackQueue` the order and position, and
`PlaybackController` keeps them in step and drives the player.

- **An edit to the queue reaches the player as a notification**, and the player moves its
  cursor to match.
- **Play now is the exception.** The controller ignores that notification while it replaces
  the queue and sets the cursor itself. Following the edit would briefly load the old
  queue's next item.
- **While shuffled, reordering changes only the shuffled order**, which is the one the Queue
  panel shows. It isn't saved.
- **Resume positions belong to queue entries**, not media: an item taken off the queue
  forgets its place. They are saved on pause, stop, moving on and quitting.
- **Alfie reads and draws subtitle files itself.** AVFoundation can't open SRT, nor play
  WebVTT beside a video.
- **Subtitle text follows both cue times and the progress tick.** The tick alone is up to a
  quarter of a second late, and cue times alone miss a seek while paused.
- **A linked file turns off the video's own subtitles**, even while it is hidden. macOS can
  turn those on by itself, and the two would overlap.
- In the code these are captions: a subtitle there is the tags under a title.
