#!/bin/bash
#
# Turns the screenshot suite's result bundle into the image sets the Help book and the website
# publish.
#
#   Scripts/export-screenshots.sh <result-bundle.xcresult> <site-images-dir> <help-images-dir>
#
# extract-screenshot-attachments.sh recovers each capture as an sRGB PNG named by its slug. The
# table below maps every slug to the file each page set references, the width that file is
# published at and the radius its corners are cut to; the capture is scaled down to that width, and
# a `-dark` slug becomes the same file name with a `-dark` suffix.
#
# Owns both output directories outright: they are replaced only once every image in the table has
# been written, so a skipped suite or a missing capture leaves the published images as they were.

set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: $(basename "$0") <result-bundle> <site-images-dir> <help-images-dir>" >&2
  exit 2
fi

BUNDLE="$1"
SITE_IMAGES="$2"
HELP_IMAGES="$3"

# <set> <slug> <published file name> <published width in pixels> <corner radius in capture pixels>
#
# A sheet is captured as a rectangle of the window behind it, so its corners are cut to the sheet's
# own radius. A window capture arrives with transparent corners already, and takes 0.
readonly TABLE="
help logbook-window logbook-window 1400 0
help violations violations 1400 0
help data-sources data-sources 1400 0
help finding-inspector finding-inspector 520 0
help logbook-settings logbook-settings 1100 26
help logbook-rules logbook-rules 1100 26
help apply-review apply-review 960 26
help apply-backup apply-backup 960 26
help setup-aircraft setup-aircraft 1020 26
help app-settings app-settings 920 0
site logbook-window window 2200 0
site violations violations 1600 0
site data-sources data-sources 1600 0
site apply-review apply 1280 26
site logbook-rules rules 1520 26
"

for TOOL in magick cwebp; do
  command -v "${TOOL}" >/dev/null ||
    { echo "error: ${TOOL} is not installed (brew install ${TOOL})" >&2; exit 1; }
done

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
mkdir -p "${WORK}/captures" "${WORK}/site" "${WORK}/help"

"$(dirname "$0")/extract-screenshot-attachments.sh" "${BUNDLE}" "${WORK}/captures" >/dev/null

# cwebp embeds neither a timestamp nor a version string, so the encode is byte-identical run to run:
# -exact preserves the RGB under the transparent pixels a window capture's rounded corners carry,
# and -sharp_yuv earns its cost on UI text.
publish() {
  local set="$1" slug="$2" name="$3" width="$4" radius="$5" suffix="$6"
  local capture="${WORK}/captures/${slug}${suffix}.png"
  [ -f "${capture}" ] || { echo "error: the run attached no capture named ${slug}${suffix}" >&2; exit 1; }

  local capture_width
  capture_width="$(magick identify -format '%w' "${capture}")"
  if [ "${capture_width}" -lt "${width}" ]; then
    echo "error: ${slug}${suffix} is ${capture_width} pixels wide, narrower than the ${width} it is published at" >&2
    exit 1
  fi

  if [ "${radius}" -gt 0 ]; then
    magick "${capture}" -alpha set \
      \( +clone -alpha transparent -fill white \
        -draw "roundrectangle 0,0 %[fx:w-1],%[fx:h-1] ${radius},${radius}" \) \
      -compose DstIn -composite "${WORK}/rounded.png"
    capture="${WORK}/rounded.png"
  fi

  magick "${capture}" -filter Lanczos -resize "${width}x" "${WORK}/resized.png"
  cwebp -quiet -q 90 -m 6 -sharp_yuv -exact "${WORK}/resized.png" -o "${WORK}/${set}/${name}${suffix}.webp"
}

while read -r SET SLUG NAME WIDTH RADIUS; do
  [ -n "${SET}" ] || continue
  publish "${SET}" "${SLUG}" "${NAME}" "${WIDTH}" "${RADIUS}" ""
  publish "${SET}" "${SLUG}" "${NAME}" "${WIDTH}" "${RADIUS}" "-dark"
done <<<"${TABLE}"

install_set() {
  local set="$1" destination="$2"
  rm -rf "${destination}"
  mkdir -p "${destination}"
  cp "${WORK}/${set}"/*.webp "${destination}/"
  for webp in "${WORK}/${set}"/*.webp; do
    echo "${destination}/$(basename "${webp}")"
  done
}

install_set site "${SITE_IMAGES}"
install_set help "${HELP_IMAGES}"
