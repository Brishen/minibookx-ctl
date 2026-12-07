# Plasma panel widget

The optional widget adds a MiniBook X Controller icon to a KDE Plasma 6 panel
or system tray. Hover over it for the profile, CPU temperature and fan duty;
click it for the full status. The icon changes when the fan is idle, and
asks for attention when the high-temperature override is active, fan feedback
fails, a config edit is rejected or the status cannot be read.

The widget is read-only. Every five seconds it runs `minibookx-ctl --status` as
your user and shows the result. It cannot change profiles, start or stop the
service, or edit the configuration. To change settings, follow
[configuration](configuration.md).

## Prerequisites

- Plasma 6.
- The controller is [installed](install.md) and `minibookx-ctl --status` works
  in a terminal as your ordinary user.
- The widget folder `contrib/kde/io.github.ishad0w.minibookxctl` from a source
  checkout or a release archive that contains it.

## Install

**NixOS:** the package installs the widget with the controller. With Plasma
enabled, skip to [add it to the panel](#add-it-to-the-panel).

**Other distributions:** install it for your user from the folder that
contains `contrib`:

```sh
kpackagetool6 --install contrib/kde/io.github.ishad0w.minibookxctl
```

This copies the widget to `~/.local/share/plasma/plasmoids/`. It does not
change the service or need `sudo`.

## Add it to the panel

Choose one:

- **System tray:** right-click the tray arrow, open **Configure System Tray →
  Entries**, and set **MiniBook X Controller** to **Always shown**.
- **Panel:** right-click the panel, choose **Add or Manage Widgets**, search for
  **MiniBook X Controller**, and drag it onto the panel.

If it does not appear in the list, log out and back in.

## Check it

Hover over the icon. A running service shows text such as
`Balance · CPU 52 °C · fan 35%`; with `fan_control = false` it shows firmware
fan control instead of temperatures. Compare with the terminal:

```sh
minibookx-ctl --status
```

The popup's values come from the same report. See
[diagnostic fields](../reference/diagnostics.md#service-status) for what each value
does and does not establish. The fan speed reading is uncalibrated and is not
RPM.

| Widget shows | Meaning |
|---|---|
| Service is not running | No live controller; see [troubleshooting](troubleshooting.md) |
| Starting or recovering | A complete status snapshot is not yet available |
| minibookx-ctl was not found on the desktop's PATH | Plasma cannot find the executable; check `systemctl --user show-environment` and log out and back in after installing |
| Another error | The first line of the status command's error; run `minibookx-ctl --status` for details |

## Update

Remove the installed copy and install the new folder, then log out and back in
so Plasma reloads it:

```sh
rm -r ~/.local/share/plasma/plasmoids/io.github.ishad0w.minibookxctl
kpackagetool6 --install contrib/kde/io.github.ishad0w.minibookxctl
```

On NixOS, updating the controller package updates the widget.

## Remove

Remove the icon from the panel or hide it in **Configure System Tray →
Entries**. Then, except on NixOS, delete the installed copy:

```sh
rm -r ~/.local/share/plasma/plasmoids/io.github.ishad0w.minibookxctl
```

Removing the widget does not affect the controller service.
