#!/usr/bin/env bash
# Build the ERPNext + Education image. App versions live in apps.json.
# Builds locally by default; set PUSH_IMAGE=registry/path/name:tag to also tag and push.
# CI (.github/workflows/build.yml) builds on GitHub and pushes to ghcr.io.
set -euo pipefail
# Read the whole script before running it, so editing it mid-build can't break the run.
{
cd "$(dirname "$0")"

# Optional local, git-ignored settings.
if [ -f .env ]; then set -a; . ./.env; set +a; fi

IMAGE="${IMAGE:-ghcr.io/muhammadyusuf-kurbonov/erpnext-education:version-16}"
# Links the image to its source repo on GHCR (OCI label); optional.
IMAGE_SOURCE="${IMAGE_SOURCE:-https://github.com/muhammadyusuf-kurbonov/erpnext-education}"
PUSH_IMAGE="${PUSH_IMAGE:-}"
FRAPPE_BRANCH="${FRAPPE_BRANCH:-version-16}"
# frappe_docker commit used as the build context (resources/). ./Containerfile is
# a copy of its images/custom/Containerfile; keep the two in step when bumping.
FRAPPE_DOCKER_REF="${FRAPPE_DOCKER_REF:-f5c32e532c6b3d1549ad4a530f7e5a7d4d2d76e9}"
APPS_JSON="${APPS_JSON:-apps.json}"
# Runtime versions of frappe/base:<FRAPPE_BRANCH>. We build the base ourselves
# (images/custom) only to leave out Chromium and wkhtmltopdf.
case "$FRAPPE_BRANCH" in
  version-16) default_python=3.14.10 default_node=24 default_debian=trixie ;;
  *) echo "build.sh: no runtime versions for $FRAPPE_BRANCH; set PYTHON_VERSION, NODE_VERSION, DEBIAN_BASE" >&2
     default_python="" default_node="" default_debian="" ;;
esac
PYTHON_VERSION="${PYTHON_VERSION:-$default_python}"
NODE_VERSION="${NODE_VERSION:-$default_node}"
DEBIAN_BASE="${DEBIAN_BASE:-$default_debian}"
: "${PYTHON_VERSION:?}" "${NODE_VERSION:?}" "${DEBIAN_BASE:?}"

# Shallow checkout of the pinned frappe_docker commit.
if [ "$(git -C frappe_docker rev-parse HEAD 2>/dev/null)" != "$FRAPPE_DOCKER_REF" ]; then
  rm -rf frappe_docker
  git init -q frappe_docker
  git -C frappe_docker fetch -q --depth 1 https://github.com/frappe/frappe_docker "$FRAPPE_DOCKER_REF"
  git -C frappe_docker checkout -q FETCH_HEAD
fi

echo "Building $IMAGE"
# apps.json is passed as a BuildKit secret, so changes to it don't invalidate the
# cache on their own; CACHE_BUST forces a rebuild whenever its content changes.
# Set CACHE_BUST yourself (e.g. CACHE_BUST=$(date +%s)) to re-clone branch-tracked
# apps such as erpnext version-16 when the apps file hasn't changed.
CACHE_BUST="${CACHE_BUST:-$(sha256sum "$APPS_JSON" | cut -d' ' -f1)}"
DOCKER_BUILDKIT=1 docker build \
  --build-arg=FRAPPE_PATH=https://github.com/frappe/frappe \
  --build-arg=FRAPPE_BRANCH="$FRAPPE_BRANCH" \
  --build-arg=PYTHON_VERSION="$PYTHON_VERSION" \
  --build-arg=NODE_VERSION="$NODE_VERSION" \
  --build-arg=DEBIAN_BASE="$DEBIAN_BASE" \
  --build-arg=INSTALL_CHROMIUM=false \
  --build-arg=INSTALL_WKHTMLTOPDF=false \
  --build-arg=CACHE_BUST="$CACHE_BUST" \
  --secret=id=apps_json,src="$PWD/$APPS_JSON" \
  --label=org.opencontainers.image.source="$IMAGE_SOURCE" \
  --label=org.opencontainers.image.description="ERPNext v16 + Frappe Education" \
  --label=org.opencontainers.image.licenses=LicenseRef-MITNC-1.0 \
  --tag="$IMAGE" \
  --file=Containerfile \
  frappe_docker
echo "Built $IMAGE"

if [ -n "$PUSH_IMAGE" ]; then
  docker tag "$IMAGE" "$PUSH_IMAGE"
  docker push "$PUSH_IMAGE"
  echo "Pushed $PUSH_IMAGE"
fi
exit
}
