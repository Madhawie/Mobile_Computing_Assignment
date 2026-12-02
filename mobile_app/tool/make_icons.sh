#!/bin/sh
# Makes the Android launcher icons and launch image (macOS only: uses sips).
# Run from mobile_app/:  sh tool/make_icons.sh
#   design/icon.png              the app icon (1254 px, silhouette in the middle ~60 %)
#   assets/brand/opening.webp    the opening illustration (first screen, launch screen)
set -e
res=android/app/src/main/res
tmp=$(mktemp -d)
# Older phones show the icon as it is: crop closer so the figure fills it.
sips -c 880 880 --cropOffset 190 190 design/icon.png --out "$tmp/tight.png" >/dev/null
for pair in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
  d=${pair%%:*}; k=${pair##*:}
  legacy=$(echo "48*$k/1" | bc); full=$(echo "108*$k/1" | bc)
  sips -s format png -z "$legacy" "$legacy" "$tmp/tight.png" --out "$res/mipmap-$d/ic_launcher.png" >/dev/null
  # Android 8+ (adaptive icon): the phone shows the middle of a 108 dp square
  # in its own shape; the whole image already has the right margin.
  sips -s format png -z "$full" "$full" design/icon.png --out "$res/mipmap-$d/ic_launcher_foreground.png" >/dev/null
done
mkdir -p "$res/drawable-nodpi"
sips -s format png -z 600 600 assets/brand/opening.webp --out "$res/drawable-nodpi/launch_image.png" >/dev/null
rm -rf "$tmp"
echo "icons and launch image written"
