return {
  mode = "{{ mode }}",
  colorscheme = "retrobox",
  background = "{{ mode }}",
  wallpaper_background = "#{{ colors.background.default.hex_stripped }}",
  palette = {
    base00 = "#{{ colors.surface.default.hex_stripped }}",
    base01 = "#{{ colors.surface_container_low.default.hex_stripped }}",
    base02 = "#{{ colors.surface_container.default.hex_stripped }}",
    base03 = "#{{ colors.outline_variant.default.hex_stripped }}",
    base04 = "#{{ colors.on_surface_variant.default.hex_stripped }}",
    base05 = "#{{ colors.on_surface.default.hex_stripped }}",
    base06 = "#{{ colors.primary_fixed.default.hex_stripped }}",
    base07 = "#{{ colors.surface_bright.default.hex_stripped }}",
    base08 = "#{{ colors.error.default.hex_stripped }}",
    base09 = "#{{ colors.error_container.default.hex_stripped }}",
    base0A = "#{{ colors.tertiary.default.hex_stripped }}",
    base0B = "#{{ colors.secondary.default.hex_stripped }}",
    base0C = "#{{ colors.tertiary_container.default.hex_stripped }}",
    base0D = "#{{ colors.primary.default.hex_stripped }}",
    base0E = "#{{ colors.primary_container.default.hex_stripped }}",
    base0F = "#{{ colors.secondary_container.default.hex_stripped }}"
  }
}
