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
