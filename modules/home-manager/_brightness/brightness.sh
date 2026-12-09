state="${XDG_RUNTIME_DIR:?}/brightness"
map="$state/ddc-map"
values="$state/value"
mkdir -p "$state" "$values"

case "${1:-}" in
  up) delta=5 ;;
  down) delta=-5 ;;
  *)
    echo "usage: brightness up|down" >&2
    exit 2
    ;;
esac

connector=$(hyprctl monitors -j | jq -r 'first(.[] | select(.focused)) | .name')
if [ -z "$connector" ] || [ "$connector" = null ]; then
  echo "brightness: no focused monitor" >&2
  exit 1
fi

vf="$values/$connector"
adjusted=0

clamp() {
  local v=$1 lo=$2
  if ((v < lo)); then v=$lo; fi
  if ((v > 100)); then v=100; fi
  echo "$v"
}

publish() {
  printf '%s %s\n' "$connector" "$1" >"$state/last"
}

backlight_device() {
  local d
  for d in /sys/class/drm/card*-"$connector"/*/; do
    if [ -f "${d}brightness" ] && [ -f "${d}max_brightness" ]; then
      basename "$d"
      return 0
    fi
  done
  return 1
}

set_backlight() {
  local op pct fd
  if ((delta > 0)); then op="${delta}%+"; else op="$((-delta))%-"; fi
  exec {fd}>"$values/$connector.lock"
  flock "$fd"
  pct=$(brightnessctl -d "$1" -e4 -n1 -m set "$op" 2>/dev/null | awk -F, '{ gsub("%", "", $4); print $4 }')
  publish "$pct"
  exec {fd}>&-
}

lookup_bus() {
  if [ -f "$map" ]; then
    awk -v c="$connector" '$1 == c { print $2; exit }' "$map"
  fi
}

build_map() {
  local tmp
  tmp=$(mktemp "$state/ddc-map.XXXXXX")
  ddcutil detect 2>/dev/null | awk '
    /^[^[:space:]]/ { valid = ($0 ~ /^Display [0-9]+/); bus = "" }
    /I2C bus:/ { if (match($0, /\/dev\/i2c-[0-9]+/)) bus = substr($0, RSTART + 9, RLENGTH - 9) }
    /DRM[_ ]connector:/ {
      c = $NF
      sub(/^card[0-9]+-/, "", c)
      print c, ((valid && bus != "") ? bus : "none")
    }
  ' >"$tmp" || true
  if ! awk -v c="$connector" '$1 == c { found = 1 } END { exit !found }' "$tmp"; then
    printf '%s none\n' "$connector" >>"$tmp"
  fi
  mv -f "$tmp" "$map"
}

ddc_bus() {
  local bus fd
  bus=$(lookup_bus)
  if [ -z "$bus" ]; then
    exec {fd}>"$state/ddc-map.lock"
    flock "$fd"
    bus=$(lookup_bus)
    if [ -z "$bus" ]; then
      build_map
      bus=$(lookup_bus)
    fi
    exec {fd}>&-
  fi
  echo "${bus:-none}"
}

rebuild_map() {
  local fd
  exec {fd}>"$state/ddc-map.lock"
  flock "$fd"
  rm -f "$map"
  build_map
  exec {fd}>&-
}

mark_none() {
  local fd tmp
  exec {fd}>"$state/ddc-map.lock"
  flock "$fd"
  tmp=$(mktemp "$state/ddc-map.XXXXXX")
  {
    if [ -f "$map" ]; then awk -v c="$connector" '$1 != c' "$map"; fi
    printf '%s none\n' "$connector"
  } >"$tmp"
  mv -f "$tmp" "$map"
  exec {fd}>&-
  rm -f "$vf"
}

ddc_get() {
  ddcutil --bus "$1" getvcp 10 --terse 2>/dev/null |
    awk '$1 == "VCP" && $2 == "10" && $5 > 0 { print $4, $5; found = 1 } END { exit !found }'
}

adjust_ddc() {
  local fd pct max raw tmp
  exec {fd}>"$vf.lock"
  flock "$fd"
  if [ -s "$vf" ]; then
    read -r pct max <"$vf"
  else
    if ! read -r raw max < <(ddc_get "$1"); then
      exec {fd}>&-
      return 1
    fi
    pct=$((raw * 100 / max))
  fi
  pct=$(clamp $((pct + delta)) 0)
  tmp=$(mktemp "$vf.XXXXXX")
  printf '%s %s\n' "$pct" "$max" >"$tmp"
  mv -f "$tmp" "$vf"
  exec {fd}>&-
  publish "$pct"
}

write_ddc() {
  local fd written="" pct max
  exec {fd}>"$vf.writer"
  while flock -n "$fd"; do
    while read -r pct max <"$vf" && [ "$pct $max" != "$written" ]; do
      if ! ddcutil --bus "$1" setvcp 10 $((pct * max / 100)) >/dev/null 2>&1; then
        exec {fd}>&-
        return 1
      fi
      written="$pct $max"
    done
    flock -u "$fd"
    read -r pct max <"$vf" || break
    if [ "$pct $max" = "$written" ]; then break; fi
  done
  exec {fd}>&-
}

run_ddc() {
  if ((adjusted == 0)); then
    adjust_ddc "$1" || return 1
    adjusted=1
  fi
  write_ddc "$1"
}

set_software() {
  local obj cur pct
  obj="/outputs/${connector//[^A-Za-z0-9]/_}"
  cur=$(busctl --user get-property rs.wl-gammarelay "$obj" rs.wl.gammarelay Brightness | awk '{ printf "%d", $2 * 100 + 0.5 }')
  pct=$(clamp $((cur + delta)) 10)
  busctl --user set-property rs.wl-gammarelay "$obj" rs.wl.gammarelay Brightness d "$(awk -v p="$pct" 'BEGIN { printf "%.2f", p / 100 }')"
  publish "$pct"
}

if dev=$(backlight_device); then
  set_backlight "$dev"
  exit 0
fi

bus=$(ddc_bus)
if [ "$bus" != none ]; then
  if run_ddc "$bus"; then exit 0; fi
  rebuild_map
  bus=$(ddc_bus)
  if [ "$bus" != none ] && run_ddc "$bus"; then exit 0; fi
  mark_none
fi

set_software
