# MaoFan RU/EN — documentation

[Project home](README.md) · [Русская документация](README-RU.md) · [Latest release](https://github.com/Danilka0550/luci-theme-maofan-ru/releases/latest)

## About

MaoFan RU/EN is a Russian-English localized and adapted build of [MaoFan](https://github.com/huladabang/luci-theme-maofan) for LuCI on OpenWrt. It combines a modern LuCI theme with a home-network dashboard. It is not a firmware image or a replacement for OpenWrt; it installs as packages on an existing system.

Russian is the default interface language. English can be selected from the sidebar or login page, and the selection is saved in the browser.

## Features

- Dashboard with WAN/LAN status, network traffic, connected devices, and system metrics.
- Active connection monitor with filters and connection details.
- Device cards and available device-management actions.
- Theme appearance settings, including light and dark modes.
- Russian and English translations for core MaoFan pages and dynamically generated interface elements.
- Responsive layout for mobile screens.

## Screenshots

### Dashboard

![Dark theme](docs/images/dashboard-dark.jpg)

![Light theme](docs/images/dashboard-light.jpg)

### Additional views

![Connection monitor](docs/images/connections-modal.jpg)

![Mobile interface](docs/images/mobile.jpg)

## Localization scope

Core dashboard labels, connection monitor, device cards, theme settings, buttons, hints, and MaoFan error messages have been translated. The `i18n.js` dictionary translates DOM text nodes and attributes such as `title`, `aria-label`, `placeholder`, and `alt`, including dynamically created elements.

This is an expanded DOM-dictionary localization, not a complete gettext port. Third-party LuCI applications and system messages outside MaoFan may remain in their original language. Network functions, API identifiers, interface names, protocols, and UCI configuration keys are intentionally preserved.

## Compatibility

| OpenWrt version | Package manager | Notes |
|---|---|---|
| 24.10 | opkg / IPK | IPK packages are published in releases; check dependencies and ucode LuCI availability on your firmware |
| 25.12.6 mediatek/filogic | apk / APK | Ready-made package set built for mediatek/filogic and tested on Cudy TR3000 v1 |
| Other OpenWrt 25.12 targets | apk / APK | Not validated; a target-specific APK build may be required |

LuCI with ucode is required. Compatibility is not guaranteed for every third-party OpenWrt fork or custom firmware configuration.

## Installation

### Before you start

1. Make sure you can access the router over SSH as `root`.
2. Back up your OpenWrt configuration.
3. Check free overlay storage.
4. Make sure the router has `wget` or `uclient-fetch` and access to GitHub or a working mirror.

### Install the latest release

Download the installer and run it:

```sh
wget -O /tmp/maofan-install.sh https://raw.githubusercontent.com/Danilka0550/luci-theme-maofan-ru/main/install.sh
MAOFAN_RELEASE_TAG=v1.1.3 sh /tmp/maofan-install.sh
```

If `wget` is unavailable:

```sh
uclient-fetch -O /tmp/maofan-install.sh https://raw.githubusercontent.com/Danilka0550/luci-theme-maofan-ru/main/install.sh
MAOFAN_RELEASE_TAG=v1.1.3 sh /tmp/maofan-install.sh
```

The installer detects the active package manager:
- OpenWrt 24.10: installs IPK packages using `opkg`.
- OpenWrt 25.12: installs APK packages using `apk`.

It downloads the release packages, verifies SHA256 checksums when available, checks runtime dependencies, and installs the components. Wait for the script to finish.

### After installation

1. Wait for the completion message.
2. Refresh LuCI with a cleared browser cache (usually Ctrl+F5).
3. If MaoFan was not selected automatically, choose it in LuCI appearance settings.
4. Use the Русский / English selector in the sidebar to change the language.

### Upgrade

Run the installer again with the desired release tag. You do not need to manually remove the previous version first:

```sh
MAOFAN_RELEASE_TAG=v1.1.3 sh /tmp/maofan-install.sh
```

### Uninstall

```sh
sh /tmp/maofan-install.sh --uninstall
```

The uninstaller attempts to restore the default LuCI theme and preserves `/etc/config/maofan` and network settings. A configuration backup is still recommended.

## Package components

- `luci-theme-maofan` — LuCI theme.
- `luci-app-maofan` — MaoFan dashboard and application features.
- `maofan-data` — shared project resources and data.
- `maofan-stun` — helper utility for STUN/network NAT checks.

## Build and validation

APK packages are built with the official OpenWrt 25.12.6 mediatek/filogic SDK by `scripts/build-apk-sdk.sh`. GitHub Actions checks JavaScript, shell scripts, package tests, and publishes release artifacts.

Source-level checks do not replace testing on a specific device. The currently published ready-made APK build targets mediatek/filogic. Other OpenWrt 25.12 targets may require a matching SDK build and APK architecture validation.

## Upstream

Original project: [huladabang/luci-theme-maofan](https://github.com/huladabang/luci-theme-maofan). Original Chinese documentation is preserved in [README-ZH.md](README-ZH.md).

## Support

- [GitHub Issues](https://github.com/Danilka0550/luci-theme-maofan-ru/issues)
- [Releases](https://github.com/Danilka0550/luci-theme-maofan-ru/releases)
