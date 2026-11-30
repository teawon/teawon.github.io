#!/usr/bin/env bash
# 글에 넣을 이미지를 변환해 assets/images/posts/<slug>/ 에 저장하고, 붙여 넣을 마크다운을 출력한다.
#
#   ./scripts/add-images.sh <slug> <파일 또는 폴더>...
#   예) ./scripts/add-images.sh module-federation ~/Desktop/capture
#
# - png/jpg  → webp (가로 1600px 초과 시 축소)
# - mov/mp4  → gif  (가로 960px 초과 시 축소, 12fps) — 미디움 등 다른 플랫폼과 호환되도록 gif로 맞춘다
# - gif/webp/svg → 그대로 복사
# 필요 도구: cwebp, ffmpeg, sips(macOS 기본)
set -euo pipefail

MAX_IMAGE_WIDTH=1600
MAX_GIF_WIDTH=960
WARN_SIZE_KB=2048

if [ $# -lt 2 ]; then
  echo "사용법: $0 <slug> <파일 또는 폴더>..." >&2
  exit 1
fi

slug="$1"; shift
root="$(cd "$(dirname "$0")/.." && pwd)"
out_dir="$root/assets/images/posts/$slug"
mkdir -p "$out_dir"

for tool in cwebp ffmpeg sips; do
  command -v "$tool" >/dev/null || { echo "$tool 이(가) 필요합니다." >&2; exit 1; }
done

# 인자로 받은 파일과 폴더 안의 파일을 모은다
files=()
for arg in "$@"; do
  if [ -d "$arg" ]; then
    while IFS= read -r -d '' f; do files+=("$f"); done \
      < <(find "$arg" -maxdepth 1 -type f -print0 | sort -z)
  else
    files+=("$arg")
  fi
done

snippets=()

for src in "${files[@]}"; do
  name="$(basename "$src")"
  ext="$(printf '%s' "${name##*.}" | tr '[:upper:]' '[:lower:]')"
  base="$(printf '%s' "${name%.*}" | tr '[:upper:]' '[:lower:]' | tr ' _' '--')"

  case "$ext" in
    png|jpg|jpeg)
      dest="$out_dir/$base.webp"
      width="$(sips -g pixelWidth "$src" | awk '/pixelWidth/ {print $2}')"
      resize=()
      [ "$width" -gt "$MAX_IMAGE_WIDTH" ] && resize=(-resize "$MAX_IMAGE_WIDTH" 0)
      cwebp -quiet -q 80 ${resize[@]+"${resize[@]}"} "$src" -o "$dest"
      ;;
    mov|mp4)
      dest="$out_dir/$base.gif"
      ffmpeg -loglevel error -y -i "$src" \
        -vf "fps=12,scale='min($MAX_GIF_WIDTH,iw)':-2:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" \
        "$dest"
      ;;
    gif|webp|svg)
      dest="$out_dir/$base.$ext"
      cp "$src" "$dest"
      ;;
    *)
      echo "건너뜀: $name (지원하지 않는 형식)" >&2
      continue
      ;;
  esac

  file="$(basename "$dest")"
  before_kb=$(( $(stat -f%z "$src") / 1024 ))
  after_kb=$(( $(stat -f%z "$dest") / 1024 ))
  warn=""
  [ "$after_kb" -gt "$WARN_SIZE_KB" ] && warn="  ⚠️ 2MB 초과"
  echo "$name → $file  (${before_kb}KB → ${after_kb}KB)$warn"

  snippets+=("![]({{ site.image_base }}/$slug/$file)")
done

echo
echo "── 글에 붙여 넣을 마크다운 ──"
printf '%s\n\n' ${snippets[@]+"${snippets[@]}"}
