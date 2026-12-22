# syntax=docker/dockerfile:1
# Overlay: the two Entire release binaries and the entireio/skills bundle,
# staged under /out and copied onto scratch so they land on any base. Both
# binaries are static Go builds published per architecture under the GOARCH
# name, which is what TARGETARCH carries. The build stage is a public image so
# CI needs no registry login (dhi.io does); none of it reaches the overlay.
FROM debian:trixie-slim AS build
ARG TARGETARCH
ARG ENTIRE_VERSION
ARG SKILLS_REF
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*

# Every pin is a claim about content: verify the archives against the
# release's own checksums.txt, and re-read the version after install.
RUN set -eux; \
    base="https://github.com/entireio/cli/releases/download/v${ENTIRE_VERSION}"; \
    mkdir -p /dl /out/usr/local/bin; cd /dl; \
    curl -fsSL "$base/checksums.txt" -o checksums.txt; \
    for f in "entire_linux_${TARGETARCH}.tar.gz" "git-remote-entire-linux-${TARGETARCH}.tar.gz"; do \
      curl -fsSL "$base/$f" -o "$f"; \
      grep " $f\$" checksums.txt | sha256sum -c -; \
    done; \
    tar -xzf "entire_linux_${TARGETARCH}.tar.gz" -C /out/usr/local/bin entire; \
    tar -xzf "git-remote-entire-linux-${TARGETARCH}.tar.gz" -C /out/usr/local/bin git-remote-entire; \
    chmod 0755 /out/usr/local/bin/entire /out/usr/local/bin/git-remote-entire; \
    /out/usr/local/bin/entire version | grep -q "${ENTIRE_VERSION}"

# The Entire Skills, pinned by commit. Each skill directory is declared as
# its own agent-skill@1; they live outside any agent's discovery directory,
# which the runtime assembles.
RUN set -eux; \
    mkdir -p /skills /out/usr/share/entire-skills; \
    curl -fsSL "https://codeload.github.com/entireio/skills/tar.gz/${SKILLS_REF}" \
      | tar -xz -C /skills --strip-components=1; \
    for d in /skills/skills/*/; do \
      test -f "${d}SKILL.md"; \
      cp -a "$d" "/out/usr/share/entire-skills/$(basename "$d")"; \
    done; \
    test "$(ls /out/usr/share/entire-skills | wc -l)" -eq 12

# Release archives preserve the publisher's uid (a CI runner); on an unknown
# base that may be a real account. Hand the whole tree to root.
RUN chown -R 0:0 /out

FROM scratch
COPY --from=build /out /
# Static env merges into the composed image. The binary is pinned, so
# self-update (and its update-check egress) is switched off.
ENV ENTIRE_NO_AUTO_UPDATE=1
