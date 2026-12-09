# monitor-brightness Specification

## ADDED Requirements

### Requirement: Brightness keybinds target the focused monitor

The system SHALL bind `SUPER + CTRL + =` and `XF86MonBrightnessUp` to raise, and `SUPER + CTRL + -` and `XF86MonBrightnessDown` to lower, the brightness of the monitor that currently has focus, in steps of 5 percentage points.

#### Scenario: Raise on the focused external monitor
- **WHEN** an external monitor has focus and the user presses `SUPER + CTRL + =`
- **THEN** that monitor's brightness rises by 5 percentage points and no other monitor changes

#### Scenario: Laptop key follows focus
- **WHEN** an external monitor has focus and the user presses `XF86MonBrightnessDown`
- **THEN** the external monitor dims and the laptop panel is unchanged

#### Scenario: Existing resize binds are kept
- **WHEN** the user presses `SUPER + -` or `SUPER + SHIFT + -`
- **THEN** the focused window resizes as before

### Requirement: Backend selection per monitor

The system SHALL pick the backend per connector in this order: a kernel backlight attached to the connector's DRM device, then DDC/CI on the connector's I²C bus, then per-output software gamma dimming.

#### Scenario: Laptop panel
- **WHEN** the focused connector has a backlight device under its DRM directory
- **THEN** brightness is set on that backlight device

#### Scenario: External monitor with DDC/CI
- **WHEN** the focused connector has no backlight and ddcutil maps it to an I²C bus
- **THEN** VCP feature 0x10 is set on that bus

#### Scenario: Monitor without backlight or DDC
- **WHEN** the focused connector has neither a backlight nor a DDC bus
- **THEN** only that output is dimmed through software gamma, and its brightness never drops below 10 %

### Requirement: DDC bus mapping stays correct across hotplug

The system SHALL cache the connector→bus map, SHALL discard it when Hyprland reports a monitor being added or removed, and SHALL rebuild it and retry once when a DDC write fails.

#### Scenario: Re-dock renumbers buses
- **WHEN** a monitor is unplugged and a different one is plugged in
- **THEN** the next brightness change uses a freshly detected map and adjusts the newly focused monitor

#### Scenario: Stale bus
- **WHEN** a DDC write fails
- **THEN** the map is rebuilt and the write retried once; if it fails again the monitor falls back to software dimming

### Requirement: Rapid presses are coalesced, not dropped

The system SHALL record every keypress immediately, and SHALL write only the latest value to slow hardware, with at most one hardware writer per monitor.

#### Scenario: Holding the key
- **WHEN** the user holds `SUPER + CTRL + =` on a DDC monitor for one second
- **THEN** the final hardware brightness equals the start value plus 5 points per registered repeat (clamped to 100), and no `ddcutil` process is killed

### Requirement: OSD shows the adjusted monitor's value

The OSD SHALL show the brightness percentage of the monitor that was just adjusted, on that monitor, for every backend, without polling.

#### Scenario: External monitor adjusted
- **WHEN** brightness on an external DDC monitor changes through the keybind
- **THEN** the brightness OSD appears on that monitor with its new percentage

### Requirement: DDC access without extra groups

The NixOS module SHALL load `i2c-dev` and install ddcutil's udev rules so the logged-in user can reach DDC I²C devices without belonging to an `i2c` group.

#### Scenario: Fresh host
- **WHEN** a host using this flake boots and the user logs in
- **THEN** `ddcutil detect` run as that user lists the connected external monitors
