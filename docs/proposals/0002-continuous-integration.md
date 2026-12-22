# 0002 Continuous integration

**Status:** In progress. The workflow is committed but has never run. Next step: the
owner decides whether to put the repository on GitHub.

## Problem

Nothing checks a change unless someone is at the Mac. The end-to-end suite takes about
10 minutes of the mouse and keyboard, so neither an agent nor a second task can run
alongside it.

## Done so far

`.github/workflows/check.yml` (`0980aec`) runs the kit's unit tests and an unsigned app
build on every push and pull request. It uses GitHub's `macos-26` runner, whose
default is Xcode 26.6 (the project needs the macOS 26 SDK). The UI suite stays a manual
step before merging.

`.github/workflows/release.yml` builds the disk image on a version tag and drafts a
release with it.

The repository has no remote, so neither workflow has ever run.

**Done when:** a push shows a green or red result without anyone at the Mac.

## Later: the UI suite in CI

This is possible, but not yet tried. GitHub's hosted macOS runners are VMs with a
logged-in desktop session, so XCUITest can drive the app. What it would need:

- **A signed test runner.** The UI job builds with the project's ad-hoc signing,
  without `CODE_SIGNING_ALLOWED=NO`.
- **UI automation without a password prompt.** Run
  `sudo automationmodetool enable-automationmode-without-authentication` first. This is
  the known fix in CI; it changes a security setting, but only on a throwaway VM.
- **No permission dialogs.** This is the real risk. There are reports of a
  screen-access dialog during macOS UI tests on GitHub's VMs that can't be answered,
  with no confirmed fix. Granting the permissions in advance (as CircleCI does with an
  orb) may be needed.

Likely trouble in this suite:
- the fixed pause in scenario 24, and the drag scenarios (7b, 8b), on a slower machine;
- clicks by position, if the runner's screen differs from the owner's.

macOS minutes cost about 10 times Linux ones, so a run of about 10 minutes is best
started by hand (`workflow_dispatch`), or only on pull requests.

The other way is a self-hosted runner on a spare Mac with a logged-in session.
Permissions are granted once there, and it uses no billed minutes.

Sources:
- [Apple forums: password prompt for UI tests in CI](https://developer.apple.com/forums/thread/793307)
- [Apple forums: screen-access dialog on GitHub Actions](https://developer.apple.com/forums/thread/806451)
- [CircleCI: testing macOS apps](https://circleci.com/docs/testing-macos)
