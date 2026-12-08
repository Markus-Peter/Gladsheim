# Gladsheim – Fedora Atomic KDE (Kinoite) images, one per spin (spins/*.md).
# The CI passes SPIN, BASE and FEDORA_VERSION from the spin note; the build
# reads what to install from apps/*.md via build_files/apps.py.
ARG FEDORA_VERSION=45
ARG BASE=kinoite

# Build context: the repo, mounted into the build step (not copied into the image)
FROM scratch AS ctx
COPY . /

# The software lists for this spin, worked out from the notes
FROM registry.fedoraproject.org/fedora:${FEDORA_VERSION} AS lists
ARG SPIN
COPY apps /src/apps
COPY spins /src/spins
COPY build_files/apps.py /src/apps.py
# Fedora's container image has no Python
RUN dnf5 -y install --setopt=install_weak_deps=False python3 \
    && python3 -I /src/apps.py lists --root /src --spin "${SPIN}" --out /out

FROM quay.io/fedora-ostree-desktops/${BASE}:${FEDORA_VERSION}

ARG SPIN
ARG IMAGE_VENDOR=markus-peter
LABEL org.opencontainers.image.description="Gladsheim – Fedora Atomic KDE (${SPIN})" \
      org.opencontainers.image.source="https://github.com/Markus-Peter/Gladsheim" \
      containers.bootc="1"

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=lists,source=/out,target=/lists \
    --mount=type=cache,dst=/var/cache/libdnf5 \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=secret,id=GITHUB_TOKEN \
    IMAGE_VENDOR="${IMAGE_VENDOR}" /ctx/build_files/build.sh

RUN bootc container lint
