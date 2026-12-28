# feeder: merge several RSS/Atom feeds into one Atom feed

# Build the virtualenv using Chainguard's Python dev image (pip, build tools)
# DL3007: Chainguard only publishes `latest` tags for free. The digest is
# pinned, so Renovate proposes base image updates as PRs that have to pass CI.
# hadolint ignore=DL3007
FROM cgr.dev/chainguard/python:latest-dev@sha256:5e91a3834913ff4e251b9ed79c1a9bb80e8bfb85c1a931a7f6955c49bdbb704b AS build

# The venv lives in /opt/venv, not in /home/nonroot (mode 0700): Kubernetes
# may run the pod as a different UID (e.g. runAsUser: 65534), which must
# still be able to read it. A venv cannot be moved, so create it in place.
USER 0
RUN mkdir -p /opt/venv /app/out /app/config && chown nonroot:nonroot /opt/venv /app/out
USER nonroot

COPY requirements.txt /tmp/requirements.txt
RUN python -m venv /opt/venv && \
    /opt/venv/bin/pip install --disable-pip-version-check --no-cache-dir -r /tmp/requirements.txt && \
    # pip/setuptools are never used at runtime and would only add CVE findings
    /opt/venv/bin/pip uninstall --yes pip setuptools wheel

# Copy the virtualenv into the minimal distroless Chainguard Python runtime
# hadolint ignore=DL3007
FROM cgr.dev/chainguard/python:latest@sha256:5e04c143c732c2d329d4602ecda2a8939ec5f4928109e55e4f468fb45ec3fa5b

# OCI Labels
LABEL org.opencontainers.image.title="feeder"
LABEL org.opencontainers.image.description="Merges several RSS/Atom feeds into one Atom feed"
LABEL org.opencontainers.image.vendor="tuxpeople"
LABEL org.opencontainers.image.source="https://github.com/tuxpeople/feeder"

COPY --from=build /opt/venv /opt/venv
# Application files stay owned by root: the app only reads them
# Default locations: sources in /app/config/urls.txt, output /app/out/feed.xml
# (mount a writable volume to /app/out with a read-only root filesystem)
COPY --from=build /app /app
COPY feeder.py /app/

# PYTHONUNBUFFERED: log output straight to stdout/stderr
# PYTHONDONTWRITEBYTECODE: the root filesystem is read-only in Kubernetes
ENV PATH="/opt/venv/bin:$PATH" \
    VIRTUAL_ENV="/opt/venv" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

# Chainguard's nonroot user
USER 65532
WORKDIR /app
ENTRYPOINT ["/opt/venv/bin/python", "/app/feeder.py"]
