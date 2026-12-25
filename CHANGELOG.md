# Changelog

What changes for people who use Alfie. Versions follow
[Semantic Versioning](https://semver.org).

## Unreleased

- Subtitles: drop an SRT or WebVTT file on a playing video or on a video's details, or add
  one from the player bar or the details. It stays with the video. Press + or - to change their size.
- Messages show at the bottom left, and a cross closes them early.
- In full screen the player bar hides until you move the pointer.
- The display no longer goes to sleep while a video plays.
- Selecting works the same in the grid and the list: ⇧ with a click or an arrow key selects
  everything in between, and less again when you go back.
- Add to queue on a selected item adds everything selected, in the order shown.
- Double-clicking in a selection plays all of it.
- Pressing Play on a video always shows it, and Next stays paused if playback was.
- ⌘ with an arrow key moves within the text you are typing instead of changing the item or
  the volume.
- Fixed: the "Now playing" row's right-click menu could act on the item before it.
- Fixed: clicks and keys could reach the Library hidden behind a video.
- Fixed: ⌘- and ⇧-clicks in the grid could do nothing after the details opened.
- Fixed: a tag's right-click menu left out new categories.
- Fixed: in full screen, Esc and the arrow keys did not reach an open menu.
- Fixed: clicking outside the search field now leaves it.
- Fixed: the selected folder's name was white on white in the dialogs that choose files.
- The white outline on the player bar and the search and tag fields shows only when Keyboard
  navigation is on in System Settings.

## 1.0.0

The first public release.

- Library of linked video and audio files, as a grid or a list, with sorting, grouping,
  search and video previews.
- Tags in your own categories, for one item or many at once.
- A queue that is kept between launches.
- A built-in player with full screen, shuffle and repeat, and shortcuts you can change.
