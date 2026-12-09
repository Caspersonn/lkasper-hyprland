state="${XDG_RUNTIME_DIR:?}/brightness"
sock="$XDG_RUNTIME_DIR/hypr/${HYPRLAND_INSTANCE_SIGNATURE:?}/.socket2.sock"

socat -U - "UNIX-CONNECT:$sock" | while IFS= read -r line; do
  case "$line" in
    'monitoradded>>'* | 'monitorremoved>>'*)
      echo "$line"
      rm -rf "$state/ddc-map" "$state/value"
      ;;
  esac
done
