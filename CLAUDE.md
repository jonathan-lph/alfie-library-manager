# Alfie

Read [docs/definition-of-done.md](docs/definition-of-done.md) before changing anything: it
holds the conventions, the build and test commands, and the commit rules. Design is in
[docs/architecture.md](docs/architecture.md) and [docs/ux-spec.md](docs/ux-spec.md); the
E2E seed, scenarios and XCUITest pitfalls are in [docs/testing.md](docs/testing.md).
Unfinished planned work is in [docs/proposals/](docs/proposals/README.md); check it
before starting on an area.

- Unit tests, safe to run any time: `swift test --package-path MediaCatalogueKit`
- UI tests: the full suite takes over the mouse and keyboard for several minutes. Ask
  the user before running it. While iterating, run single tests with
  `-only-testing:` (see the Definition of Done).
- Never commit `dd/` (build output).
