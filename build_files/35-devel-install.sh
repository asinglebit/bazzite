#!/usr/bin/bash
# Compilers and headers for building projects on this machine.
set -euxo pipefail

CTX="${CTX:-/ctx}"

# In the image because `just switch` drops anything layered on with rpm-ostree.
dnf5 install -y \
    clang \
    gcc-c++ \
    lld \
    llvm

# For the Pay Per Paper Tauri debugger; the base image already ships the runtime halves.
dnf5 install -y \
    dbus-devel \
    gtk3-devel \
    webkit2gtk4.1-devel \
    libsoup3-devel \
    libappindicator-gtk3-devel \
    libX11-devel
