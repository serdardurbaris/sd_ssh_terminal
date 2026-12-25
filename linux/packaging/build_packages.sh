#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUNDLE_DIR="${ROOT_DIR}/build/linux/x64/release/bundle"
DIST_DIR="${ROOT_DIR}/dist"
DESKTOP_SRC="${ROOT_DIR}/linux/runner/resources/com.serdardurbaris.sd_ssh_terminal.desktop"
ICON_SRC="${ROOT_DIR}/linux/runner/resources/app_icon.png"

if [ ! -d "${BUNDLE_DIR}" ]; then
  echo "Error: Linux release bundle not found at ${BUNDLE_DIR}" >&2
  echo "Run 'flutter build linux --release' first." >&2
  exit 1
fi

RAW_VERSION="${1:-${APP_VERSION:-}}"
if [ -z "${RAW_VERSION}" ] && [[ "${GITHUB_REF_NAME:-}" == v* ]]; then
  RAW_VERSION="${GITHUB_REF_NAME#v}"
fi
if [ -z "${RAW_VERSION}" ]; then
  RAW_VERSION="$(grep -E '^version:' "${ROOT_DIR}/pubspec.yaml" | head -n1 | sed -E 's/^version:[[:space:]]*([^+[:space:]]+).*/\1/')"
fi
VERSION="${RAW_VERSION#v}"
RPM_VERSION="${VERSION//[-+]/_}"

mkdir -p "${DIST_DIR}"

WORK_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

# 1. Build .tar.gz
tar -czf "${DIST_DIR}/sd_ssh_terminal-linux-x64.tar.gz" -C "${BUNDLE_DIR}" .

# 2. Build .deb
DEB_ROOT="${WORK_DIR}/deb"
mkdir -p \
  "${DEB_ROOT}/DEBIAN" \
  "${DEB_ROOT}/opt/sd-ssh-terminal" \
  "${DEB_ROOT}/usr/bin" \
  "${DEB_ROOT}/usr/share/applications" \
  "${DEB_ROOT}/usr/share/icons/hicolor/256x256/apps" \
  "${DEB_ROOT}/usr/share/pixmaps"

cp -a "${BUNDLE_DIR}/." "${DEB_ROOT}/opt/sd-ssh-terminal/"
ln -s /opt/sd-ssh-terminal/sd_ssh_terminal "${DEB_ROOT}/usr/bin/sd_ssh_terminal"
install -m 0644 "${DESKTOP_SRC}" "${DEB_ROOT}/usr/share/applications/com.serdardurbaris.sd_ssh_terminal.desktop"
install -m 0644 "${ICON_SRC}" "${DEB_ROOT}/usr/share/icons/hicolor/256x256/apps/com.serdardurbaris.sd_ssh_terminal.png"
install -m 0644 "${ICON_SRC}" "${DEB_ROOT}/usr/share/pixmaps/com.serdardurbaris.sd_ssh_terminal.png"

cat > "${DEB_ROOT}/DEBIAN/control" <<EOF
Package: sd-ssh-terminal
Version: ${VERSION}
Section: net
Priority: optional
Architecture: amd64
Maintainer: Serdar Durbaris <serdardurbaris@users.noreply.github.com>
Homepage: https://github.com/serdardurbaris/sd_ssh_terminal
Depends: libgtk-3-0 | libgtk-3-0t64, liblzma5, libstdc++6, libc6
Description: SD SSH Terminal & File Browser
 A fast, cross-platform desktop SSH2 terminal and dual-pane SFTP file browser
 powered by Flutter and Rust.
EOF

cat > "${DEB_ROOT}/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
EOF
chmod 0755 "${DEB_ROOT}/DEBIAN/postinst"

cat > "${DEB_ROOT}/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
EOF
chmod 0755 "${DEB_ROOT}/DEBIAN/postrm"

dpkg-deb --build --root-owner-group "${DEB_ROOT}" "${DIST_DIR}/sd_ssh_terminal-linux-x64.deb"

# 3. Build .rpm
RPM_TOPDIR="${WORK_DIR}/rpmbuild"
mkdir -p "${RPM_TOPDIR}"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}

cat > "${RPM_TOPDIR}/SPECS/sd-ssh-terminal.spec" <<EOF
%define debug_package %{nil}
%define _build_id_links none
%global __os_install_post %{nil}

Name:           sd-ssh-terminal
Version:        ${RPM_VERSION}
Release:        1
Summary:        SD SSH Terminal & File Browser
License:        MIT
URL:            https://github.com/serdardurbaris/sd_ssh_terminal
AutoReqProv:    no
Requires:       libgtk-3.so.0()(64bit)

%description
A fast, cross-platform desktop SSH2 terminal and dual-pane SFTP file browser
powered by Flutter and Rust.

%install
mkdir -p %{buildroot}/opt/sd-ssh-terminal
mkdir -p %{buildroot}/usr/bin
mkdir -p %{buildroot}/usr/share/applications
mkdir -p %{buildroot}/usr/share/icons/hicolor/256x256/apps
mkdir -p %{buildroot}/usr/share/pixmaps
cp -a "${BUNDLE_DIR}/." %{buildroot}/opt/sd-ssh-terminal/
ln -s /opt/sd-ssh-terminal/sd_ssh_terminal %{buildroot}/usr/bin/sd_ssh_terminal
install -m 0644 "${DESKTOP_SRC}" %{buildroot}/usr/share/applications/com.serdardurbaris.sd_ssh_terminal.desktop
install -m 0644 "${ICON_SRC}" %{buildroot}/usr/share/icons/hicolor/256x256/apps/com.serdardurbaris.sd_ssh_terminal.png
install -m 0644 "${ICON_SRC}" %{buildroot}/usr/share/pixmaps/com.serdardurbaris.sd_ssh_terminal.png

%post
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi

%postun
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database -q /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi

%files
/opt/sd-ssh-terminal
/usr/bin/sd_ssh_terminal
/usr/share/applications/com.serdardurbaris.sd_ssh_terminal.desktop
/usr/share/icons/hicolor/256x256/apps/com.serdardurbaris.sd_ssh_terminal.png
/usr/share/pixmaps/com.serdardurbaris.sd_ssh_terminal.png
EOF

rpmbuild --define "_topdir ${RPM_TOPDIR}" -bb --target x86_64 "${RPM_TOPDIR}/SPECS/sd-ssh-terminal.spec"
cp "${RPM_TOPDIR}/RPMS/x86_64/"*.rpm "${DIST_DIR}/sd_ssh_terminal-linux-x64.rpm"

echo "Built Linux packages in ${DIST_DIR}:"
ls -lh "${DIST_DIR}/sd_ssh_terminal-linux-x64.tar.gz" "${DIST_DIR}/sd_ssh_terminal-linux-x64.deb" "${DIST_DIR}/sd_ssh_terminal-linux-x64.rpm"
