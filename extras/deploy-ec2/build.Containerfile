# Build image for the release binary: the same OS as the EC2 instance (Amazon
# Linux 2023, x86_64, glibc 2.34), so the binary runs there. A binary built on a
# newer distro fails on the instance with "GLIBC_2.xx not found", and SBCL's own
# recent binaries are built that way, so SBCL is compiled here from source.
# Used by build-release.sh; you do not need to run it by hand.
#
# Pins: each sum is of the .tar.bz2. SBCL's signed list (sbcl-<v>-crhodes.asc)
# gives the sum of the uncompressed .tar, to cross-check:
#   bunzip2 -c <file>.tar.bz2 | sha256sum

# Stage 1: compile SBCL (the version in .lisp-versions) with an older official
# SBCL binary that still runs on glibc 2.34.
FROM docker.io/library/amazonlinux:2023 AS sbcl
# build-release.sh removes this stage (about 1 GB) once the final image exists.
LABEL deploy-build-stage=sbcl
ARG SBCL_VERSION=2.6.10
ARG SBCL_SOURCE_SHA256=c23eac1d0aa9ae0add7eb741f3c91b816f5ce216147f37b99da1578e5261b17c
ARG BOOT_VERSION=2.5.0
ARG BOOT_SHA256=ac430fe7cf6b4a8d4dc8e0a2371265b6c6605dba06874a9c93521222292769a2
RUN dnf install -y bzip2 tar gzip gcc make findutils && dnf clean all
RUN set -eu; base=https://downloads.sourceforge.net/project/sbcl/sbcl; \
    curl -fsSL -o /tmp/boot.tar.bz2 "$base/${BOOT_VERSION}/sbcl-${BOOT_VERSION}-x86-64-linux-binary.tar.bz2"; \
    echo "${BOOT_SHA256}  /tmp/boot.tar.bz2" | sha256sum -c -; \
    curl -fsSL -o /tmp/src.tar.bz2 "$base/${SBCL_VERSION}/sbcl-${SBCL_VERSION}-source.tar.bz2"; \
    echo "${SBCL_SOURCE_SHA256}  /tmp/src.tar.bz2" | sha256sum -c -; \
    mkdir /tmp/boot /tmp/src; \
    tar -xjf /tmp/boot.tar.bz2 -C /tmp/boot --strip-components=1; \
    tar -xjf /tmp/src.tar.bz2 -C /tmp/src --strip-components=1; \
    (cd /tmp/boot && INSTALL_ROOT=/opt/boot sh install.sh >/dev/null); \
    cd /tmp/src; \
    sh make.sh --xc-host="/opt/boot/bin/sbcl --core /opt/boot/lib/sbcl/sbcl.core --disable-debugger" \
      > /tmp/make.log 2>&1 || { tail -40 /tmp/make.log; exit 1; }; \
    sh install.sh >/dev/null

# Stage 2: Amazon Linux 2023 with just that SBCL.
FROM docker.io/library/amazonlinux:2023
RUN dnf install -y findutils which && dnf clean all
COPY --from=sbcl /usr/local/bin/sbcl /usr/local/bin/sbcl
COPY --from=sbcl /usr/local/lib/sbcl /usr/local/lib/sbcl
RUN sbcl --version
