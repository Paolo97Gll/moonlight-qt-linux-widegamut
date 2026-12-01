# moonlight-qt-linux-widegamut

Wide-gamut color for [moonlight-qt](https://github.com/moonlight-stream/moonlight-qt) on Linux.

This repository contains:

- `sdr-color-tag.patch`: a patch for moonlight-qt that adds the `MOONLIGHT_SDR_TAG` environment variable.
- `Dockerfile` and `build.sh`: a container that builds a Flatpak bundle from the upstream tag with the patch applied.

This is an unofficial project and is not affiliated with the Moonlight project. The patch currently applies to the 6.2.0 tag.

## The problem

A Moonlight/Sunshine stream carries no gamut information: SDR video is always signalled as Rec.709. If the host display is calibrated to a wider space (Display P3, DCI-P3, Adobe RGB...), color-managed applications on the host emit values in that space, but a color-managed Wayland compositor (for example GNOME with the `sdr-native` color mode) treats the stream as sRGB and desaturates it.

## The patch

`MOONLIGHT_SDR_TAG` declares how SDR frames are described to libplacebo, and therefore to the swapchain and the compositor. Pick the value that matches the profile of the host display:

| Value    | Primaries | White          | Curve      |
|----------|-----------|----------------|------------|
| `srgb`   | BT.709    | D65            | sRGB       |
| `p3`     | P3        | D65            | sRGB (Display P3) |
| `p3-g22` | P3        | D65            | gamma 2.2  |
| `p3-g26` | P3        | D65            | gamma 2.6  |
| `dcip3`  | P3        | DCI (~6300 K)  | gamma 2.6  |
| `adobe`  | Adobe RGB (1998) | D65     | gamma 2.2  |

Unset or `off` keeps the existing behaviour. Only the RGB primaries and transfer description of SDR frames changes: HDR frames, the YUV to RGB matrix and the color range are untouched. The setting applies to the Vulkan (libplacebo) renderer, which SDR streams only use when `PREFER_VULKAN=1` is set.

A one-time log line, `Render color tags: ...`, shows the primaries and transfer of the source frames and of the swapchain. If they differ, the compositor did not receive the requested tag and libplacebo is converting instead. Whether a color space is accepted depends on the Vulkan driver and the compositor.

Apply the patch to a moonlight-qt checkout:

```sh
git apply sdr-color-tag.patch
```

## Build the Flatpak

The image uses the official Flathub manifest (pinned to a commit in the `Dockerfile`), which builds the upstream tag. The build stops with an error if the manifest does not point to the tag expected by `build.sh`.

```sh
docker build -t moonlight-widegamut-builder .

mkdir -p out
docker run --rm --privileged \
  -e HOST_UID=$(id -u) -e HOST_GID=$(id -g) \
  -v "$PWD/out:/out" \
  -v moonlight-flatpak-data:/root/.local/share/flatpak \
  -v moonlight-flatpak-cache:/cache \
  moonlight-widegamut-builder
```

The bundle `Moonlight-<version>-sdrtag-x86_64.flatpak` and its `.sha256` are written to `out/`. The two named volumes keep the KDE runtime and build cache, so later builds are much faster. `--privileged` is needed because `flatpak-builder` uses bubblewrap inside the container. Set `-e APPSTREAM_COMPOSE=1` to also generate AppStream metadata (skipped by default).

## Install and use

```sh
sha256sum -c out/Moonlight-*-sdrtag-x86_64.flatpak.sha256
flatpak install --user --bundle out/Moonlight-*-sdrtag-x86_64.flatpak
flatpak override --user --env=PREFER_VULKAN=1 --env=MOONLIGHT_SDR_TAG=p3 com.moonlight_stream.Moonlight
flatpak run com.moonlight_stream.Moonlight
```

The bundle uses the same application ID as the official Flatpak and replaces it. Settings and pairing live in `~/.var/app/com.moonlight_stream.Moonlight`.

For GNOME 50 or later, enable the wide-gamut mode with `gdctl` (`--color-mode sdr-native`), keep the monitor in its wide-gamut mode, and check `gdctl show`.

## Host and client setup

This app has been tested only with a Windows host.

### Host (Windows, Sunshine-based server)

1. Stream with HDR off. With HDR on the host switches the virtual display to HDR, the stream stops being SDR, and the tag is not applied.
2. Assign the ICC profile of your working space (Display P3, DCI-P3, Adobe RGB...) to the display that is streamed, for example a virtual display, in Windows color management. Color-managed applications then emit values in that space.
3. Note the primaries, white point and curve of that profile: they decide which `MOONLIGHT_SDR_TAG` value to use.

### Client (Linux, GNOME)

1. Set the monitor to the preset that matches your working space. With `sdr-native`, GNOME reads the native primaries from the monitor EDID, so a preset that differs from them can still shift colors.
2. Enable the wide-gamut color mode (`sdr-native`, GNOME 50 or later) with `gdctl`; run `gdctl set --help` for the exact syntax and `gdctl show` to check the result.
3. Remove any ICC profile assigned to the monitor in the GNOME color settings, so the content is not converted twice.
4. In Moonlight, keep HDR off and use a codec your client decodes comfortably (HEVC is fine). Launch with `PREFER_VULKAN=1` and the `MOONLIGHT_SDR_TAG` value that matches the host profile (see "Install and use").
5. Check the log for `Render color tags: ...`. If the swapchain primaries match the source primaries, the compositor received the tag.

Calibration of the monitor itself is out of scope: verify the final result with a colorimeter and test patches.

## Limits

- The patch only describes the content; the host display profile and the tag you choose must match.
- Color-managed host applications emit values in the profile space. Unmanaged ones emit sRGB values and will look more saturated on a wide-gamut display.
- Chroma subsampling (4:2:0) and 8-bit video still apply to HEVC streams.

## License

GPL-3.0, the same as moonlight-qt. See `LICENSE`.
