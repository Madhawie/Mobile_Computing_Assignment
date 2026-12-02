# Little Bloom images

| File | Used for |
|---|---|
| `assets/brand/opening.webp` | First screen (language choice) and the Android launch screen |
| `design/icon.png` | App icon; `tool/make_icons.sh` makes every Android size from it (not bundled in the app) |

Both images were made by Madhawie with an AI image generator (December 2026) for this student
project, from the prompts below. They are not taken from the paper CHDR or any stock site, and
show no real person.

**Opening illustration:** a warm, gentle flat vector illustration of a young South Asian (Sri Lankan)
mother in a soft lavender dress holding her sleeping newborn, wrapped in a pink blanket, with mint-green
leaves; palette lavender #ECE6FA, purple #5E4E99, pink #E58FAE, mint #3FA27A; no text or logos.

**App icon:** a minimal flat icon of a mother and baby, mother in deep purple (#5E4E99), baby in pink
(#E58FAE), a small mint-green (#3FA27A) sprout above the baby, on plain lavender (#ECE6FA); simple
bold shapes that stay recognisable at 48 px; no text or logos.

To change the icon: replace `design/icon.png` (square, figure in the middle ~60 %) and run
`sh tool/make_icons.sh` from `mobile_app/`.
