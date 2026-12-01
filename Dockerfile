# Flatpak builder for moonlight-qt v6.2.0 (upstream repository) with the
# sdr-color-tag.patch patch (MOONLIGHT_SDR_TAG environment variable).
#
# It uses the official Flathub manifest, pinned to a commit, which builds the v6.2.0
# tag of moonlight-stream/moonlight-qt together with libplacebo, SDL3, FFmpeg and
# the other dependencies.
# Output: an installable .flatpak bundle, written to the volume mounted on /out.
FROM debian:trixie-slim

ARG DEBIAN_FRONTEND=noninteractive
# librsvg2-common: gdk-pixbuf SVG loader, used by Flatpak to validate the app icon.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        flatpak flatpak-builder bubblewrap git ca-certificates python3 patch \
        xz-utils elfutils ostree appstream \
        librsvg2-common shared-mime-info \
 && (apt-get install -y --no-install-recommends appstream-compose || true) \
 && rm -rf /var/lib/apt/lists/*

# Commit of the Flathub repository to take the manifest from (pinned for reproducibility).
# It can be changed with: docker build --build-arg FLATHUB_REF=<commit> ...
ARG FLATHUB_REF=50797df452b4044a8ee66371ab60b3be378bbfdc
RUN git clone https://github.com/flathub/com.moonlight_stream.Moonlight /work/manifest \
 && git -C /work/manifest checkout "${FLATHUB_REF}"

COPY sdr-color-tag.patch /work/manifest/sdr-color-tag.patch
COPY build.sh /usr/local/bin/build.sh
RUN chmod +x /usr/local/bin/build.sh

# The KDE runtime/SDK and the build data live in these paths: mount them as volumes
# to avoid downloading and rebuilding everything on every run.
ENV HOME=/root
VOLUME ["/root/.local/share/flatpak", "/cache", "/out"]
WORKDIR /work/manifest
ENTRYPOINT ["/usr/local/bin/build.sh"]
