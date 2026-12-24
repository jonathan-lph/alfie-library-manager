# Alfie

A Mac app for organising and playing your own video and audio files. Tag them, find them
by tag, queue them up, and watch or listen in the built-in player.

Your files stay where they are. Alfie only links to them: it never copies, moves or
changes them.

![The Library, with a video's tags and details open](docs/images/library.png)

## What it does

- **Library:** all your media as a grid or a list, sorted, grouped by tag, and searchable
  by name or tag. Hover over a video to preview it.
- **Tags in categories:** make categories that suit your collection (Genre, Place, Mood…)
  and tag one item or many at once.
- **Queue:** add single items, a selection, or everything with a tag, and drag to reorder.
  It is still there when you reopen the app.
- **Player:** video and audio with full screen, shuffle and repeat, and subtitles from SRT
  or WebVTT files.
- **Keyboard:** shortcuts for playback, search and the panels, which you can change in
  Settings.

| Queue | Tags |
|---|---|
| ![The queue beside the Library](docs/images/queue.png) | ![Tags in their categories](docs/images/tags.png) |

## Install

You need macOS 14 Sonoma or later, on Apple silicon or Intel.

1. Download **Alfie-1.0.0.dmg** from the [latest release](../../releases/latest).
2. Open it and drag **Alfie** into **Applications**.
3. Open Alfie. macOS blocks it the first time; see below.

### Opening it the first time

Alfie is a personal project and isn't signed with a paid Apple developer account, so macOS
says it can't check it. To allow it:

1. Try to open Alfie, then close the warning. Don't move the app to the Bin.
2. Open **System Settings ▸ Privacy & Security** and scroll down to **Security**.
3. Next to the message about Alfie, click **Open Anyway** and confirm.

You do this once for each version you install. If you would rather not, you can
[build it yourself](docs/development/building.md).

To check that your download is the file that was published, compare this with the
`.sha256` file in the release:

```bash
shasum -a 256 ~/Downloads/Alfie-1.0.0.dmg
```

## Getting started

1. Press ⌘O, or drag files or folders into the window, to import them.
2. Open the Tags page and create a category or two, such as Genre or Mood.
3. Back in the Library, select an item and add tags in the panel on the right. Type a new
   name to create a tag.
4. Double-click an item to play it, or press ⌘↩ to add it to the queue.

### Which files work

Alfie plays what macOS can play: usually MP4, MOV and M4V video, and MP3, M4A, AAC, WAV,
AIFF and FLAC audio. MKV and WebM files are not supported. Files that can't be played are
left out when you import, and Alfie tells you.

To add subtitles, drop an SRT or WebVTT file on a playing video or on a video's details, or
use the subtitles button in the player bar. Alfie links the file to that video, so keep the
file. While a video plays, press + or - to change their size.

If you move or rename a file on the same disk, Alfie normally still finds it. If it can't,
it says so when you play the item.

## Your data

- Alfie has no account, no analytics and no internet access: macOS's sandbox doesn't let
  it connect.
- It can read only the files and folders you import, and can't change them.
- Your tags, queue and settings are on your Mac, in
  `~/Library/Containers/dev.alfie.Alfie`. To back up your library, quit Alfie and copy
  that folder.

**To update,** replace the app in Applications with the new version. Your library stays.

**To uninstall,** delete the app and that folder. Your media files are not touched.

## Contributing

Start with the [docs](docs/README.md). What changed in each version is in the
[changelog](CHANGELOG.md). This is a personal project, so replies may be slow.

## Licence

Alfie is under the [MIT License](LICENSE). It includes the
[Inter](https://rsms.me/inter/) typeface (SIL Open Font License) and
[Lucide](https://lucide.dev) icons (ISC and MIT licences). Their notices are in
[Alfie/Acknowledgements](Alfie/Acknowledgements) and in Alfie ▸ About Alfie.
