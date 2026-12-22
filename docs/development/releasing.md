# Releasing

Alfie is ad-hoc signed, so releasing needs no developer account, but macOS makes each user
allow the app once per version.

1. Set `MARKETING_VERSION`, raise `CURRENT_PROJECT_VERSION`, and update the
   [changelog](../../CHANGELOG.md) and the file name in the [README](../../README.md).
2. Run [every test](testing.md).
3. Build and check the disk image, then try the app in it:

   ```bash
   scripts/package.sh
   ```

4. Push a tag such as `v1.0.0`. GitHub builds the disk image and drafts a release with it, to
   check and publish by hand.

Users keep their library when they update, although each build's signature differs, because
the library belongs to the bundle ID.

**With a paid developer account**, turn on Hardened Runtime, sign with a Developer ID and
notarise, and macOS opens the app without the extra step. Check then that playback and
finding moved files still work.
