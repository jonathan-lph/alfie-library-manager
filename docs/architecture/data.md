# Catalogue data

## Changing the model

Users have catalogues on disk, and tags can't be recreated from anywhere else.

- A new property that is optional or has a default needs nothing more.
- Anything else (a rename, a type change, a removal) needs a new schema version, a
  migration stage, and a test that opens a store written by the previous version. The steps
  are on `CatalogueSchemaV1`.
- Never change the bundle ID, `dev.alfie.Alfie`. The catalogue and the links to the user's
  files belong to it.

## Rules

- All changes go through `CatalogueStore` and `QueueService`, which enforce the
  [product rules](../product/library-and-tags.md).
- A failed read or save is never silent. When a write depends on a read, such as checking
  that a name is free, and the read fails, the write is refused.
- `Tag.category` is optional only because SwiftData relationships are. Every tag has one.

## Thumbnails and previews

- Thumbnails are made at import and stored with the item, so scrolling never decodes media.
- Hover previews are a cache in the app's Caches folder, never beside the media. Deleting
  them only costs making them again.
