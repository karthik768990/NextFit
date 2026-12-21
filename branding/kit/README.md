# NextFit logo kit

Three variants that follow the day's genre:

| Variant | Use on | Background | Lines and wordmark |
|---|---|---|---|
| classic | Classic (shirt) days | Bottle green `#123D2E` | Cream `#F1E7D3` |
| casual | Casual days | Black `#0E0E10` | Gold `#C9A227` |
| dayoff | Sunday | Charcoal `#2F2F33` | Beige `#D8C3A5` |

## Which file to use

- **`svg/` — the masters.** Vector, so they scale to any size with no loss. Use these for the app, print and anything new. The wordmark is already converted to outlines, so no font is needed.
  - `mark_<variant>.svg` — the symbol alone, transparent background (120×120 viewBox).
  - `app-icon_<variant>.svg` — full-bleed square with background colour (Android masks round the corners).
  - `lockup_<variant>_transparent.svg` / `lockup_<variant>_on-colour.svg` — symbol + "NextFit".
  - `notification_<variant>.svg` — simplified white-only symbol for Android status-bar icons.
- **`pdf/` — vector PDFs** of the mark and lockups, for print or design tools.
- **`png/` — lossless PNGs** with transparency where relevant: mark and app icon at 512–4096 px, lockups at 2048 and 4096 px wide, notification icons at 96–512 px.

Stroke style: round caps and joins, stroke width 4 on a 120-unit grid (7 for notification icons).
Wordmark: Playfair Display SemiBold (SIL Open Font License), outlined.
