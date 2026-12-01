#!/usr/bin/env bash
set -euo pipefail

APP_ID=com.moonlight_stream.Moonlight
MOONLIGHT_TAG="${MOONLIGHT_TAG:-v6.2.0}"
OUT="${OUT:-/out}"
BUNDLE="Moonlight-${MOONLIGHT_TAG#v}-sdrtag-x86_64.flatpak"
cd /work/manifest

# 1) Add the patch to the "moonlight" module of the manifest and check that the
#    source is the upstream repository at the requested tag.
MOONLIGHT_TAG="$MOONLIGHT_TAG" python3 - <<'PY'
import json, os
p = "com.moonlight_stream.Moonlight.json"
m = json.load(open(p))
mod = next(x for x in m["modules"] if x["name"] == "moonlight")
git = next(s for s in mod["sources"] if s.get("type") == "git")
tag = os.environ["MOONLIGHT_TAG"]
assert git["url"].rstrip("/").endswith("moonlight-stream/moonlight-qt.git"), git["url"]
if git.get("tag") != tag:
    raise SystemExit(f"The manifest uses tag {git.get('tag')}, not {tag}: "
                     f"choose a FLATHUB_REF that points to {tag}.")
if not any(s.get("path") == "sdr-color-tag.patch" for s in mod["sources"]):
    mod["sources"].append({"type": "patch", "path": "sdr-color-tag.patch"})
# AppStream metadata for software centers is not needed by a local bundle:
# "appstreamcli compose" is skipped by default. To enable it: -e APPSTREAM_COMPOSE=1
m["appstream-compose"] = os.environ.get("APPSTREAM_COMPOSE", "0") == "1"
json.dump(m, open(p, "w"), indent=2)
print(f"Manifest ready: moonlight-qt {tag} ({git['commit'][:12]}) + sdr-color-tag.patch")
PY

# 2) Flathub remote (for the KDE runtime and SDK)
flatpak remote-add --user --if-not-exists flathub \
    https://dl.flathub.org/repo/flathub.flatpakrepo

# 3) Build. --disable-rofiles-fuse: avoids the FUSE dependency inside the container.
flatpak-builder --user --disable-rofiles-fuse --force-clean \
    --install-deps-from=flathub --state-dir=/cache/flatpak-builder \
    --repo=/cache/repo /cache/build-dir "${APP_ID}.json"

# 4) Installable .flatpak bundle
mkdir -p "$OUT"
flatpak build-bundle /cache/repo "${OUT}/${BUNDLE}" "${APP_ID}" \
    --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo
sha256sum "${OUT}/${BUNDLE}" | tee "${OUT}/${BUNDLE}.sha256"

# Give ownership of the files back to the host user (if passed with -e HOST_UID/HOST_GID)
if [[ -n "${HOST_UID:-}" ]]; then
    chown "${HOST_UID}:${HOST_GID:-$HOST_UID}" "${OUT}/${BUNDLE}" "${OUT}/${BUNDLE}.sha256"
fi
echo "Done: ${OUT}/${BUNDLE}"
