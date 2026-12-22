# Fonts and icons

**Font.** Inter 4.1, one variable font file in `Alfie/DesignSystem/Fonts/`.

**Icons.** Lucide 1.88.0. To add one:

1. Copy its SVG from the `lucide-static` package and replace `currentColor` with `#000000`.
2. Give it an image set beside the others in `Alfie/Assets.xcassets/Icons/`.
3. Add a case to `Icon`. Debug builds check at launch that every icon loads.

**Notices.** Licences must travel with the app, so each asset's notice is in
`Alfie/Acknowledgements/`, unchanged from its release, and listed in `AboutPanel`. Do the
same for anything else you bundle.

**App icon.** `icon.svg` is the artwork, already on a rounded square that follows Apple's
icon grid. If it changes, remake every size in `AppIcon.appiconset` from it with
`rsvg-convert -w <pixels> icon.svg`.
