# Alfie

Read [docs/definition-of-done.md](docs/definition-of-done.md) before changing anything.
[docs/README.md](docs/README.md) lists the rest: read the page for the area you are
changing, and follow its "Writing here" rules when you edit docs.

- Unit tests, safe to run any time: `swift test --package-path MediaCatalogueKit`
- UI tests: the full suite takes over the mouse and keyboard for about 20 minutes. Ask
  the user before running it. While iterating, run single tests with `-only-testing:`
  ([docs/development/testing.md](docs/development/testing.md)).
- Never commit `dd/` (build output).
