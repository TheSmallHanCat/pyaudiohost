#!/bin/sh
# Build the Linux wheel with the native Wayland component.
# Run from the repository root inside a quay.io/pypa/manylinux_2_28 image.
# Usage: build-linux-wheel.sh OUTPUT_DIRECTORY
set -eu

output=$(realpath -m "${1:?output directory required}")
arch=$(uname -m)
work=/tmp/pyaudiohost-wheel
rm -rf "$work"
mkdir -p "$work" "$output"

/opt/python/cp312-cp312/bin/python -m venv "$work/tools"
"$work/tools/bin/pip" install --quiet "cmake>=3.24,<5" "meson>=1.3,<2" "ninja>=1.11" \
    "build>=1.2,<2" "auditwheel>=6.1,<7"
export PATH="$work/tools/bin:$PATH"
dnf install -y -q libffi-devel expat-devel

# The image's Wayland packages predate the protocol versions used by the component.
fetch() {
    curl -fsSL -o "$work/$2" "$1"
    echo "$3  $work/$2" | sha256sum -c -
    tar -xJf "$work/$2" -C "$work"
}
fetch https://gitlab.freedesktop.org/wayland/wayland/-/releases/1.22.0/downloads/wayland-1.22.0.tar.xz \
    wayland.tar.xz 1540af1ea698a471c2d8e9d288332c7e0fd360c8f1d12936ebb7e7cbc2425842
fetch https://gitlab.freedesktop.org/wayland/wayland-protocols/-/releases/1.34/downloads/wayland-protocols-1.34.tar.xz \
    wayland-protocols.tar.xz c59b27cacd85f60baf4ee5f80df5c0d15760ead6a2432b00ab7e2e0574dcafeb
meson setup "$work/wayland-build" "$work/wayland-1.22.0" --prefix=/usr/local \
    -Ddocumentation=false -Dtests=false -Ddtd_validation=false
ninja -C "$work/wayland-build" install
meson setup "$work/protocols-build" "$work/wayland-protocols-1.34" --prefix=/usr/local -Dtests=false
ninja -C "$work/protocols-build" install
export PKG_CONFIG_PATH=/usr/local/lib64/pkgconfig:/usr/local/lib/pkgconfig:/usr/local/share/pkgconfig

# The delegate otherwise looks for protocol definitions only under /usr/share.
cmake -S native/wayland -B "$work/component" -DCMAKE_BUILD_TYPE=Release \
    -DWAYLAND_PROTOCOLS_BASEDIR=/usr/local/share/wayland-protocols
cmake --build "$work/component" --parallel
cp "$work/component/libpyaudiohost-wayland.so" pyaudiohost/backends/

python -m build --wheel --outdir "$work/wheel" -C--build-option=--plat-name="linux_$arch"
# libwayland belongs to the desktop session. The component must use the system copy.
auditwheel repair --plat "manylinux_2_28_$arch" --only-plat --exclude 'libwayland-*.so.0' \
    --wheel-dir "$output" "$work"/wheel/*.whl

wheel=$(ls "$output"/pyaudiohost-*-py3-none-manylinux_2_28_"$arch".whl)
python -m zipfile -l "$wheel" | grep -q 'pyaudiohost/backends/libpyaudiohost-wayland.so'
if python -m zipfile -l "$wheel" | grep -q '\.libs/'; then
    echo "The wheel must not bundle shared libraries: $wheel" >&2
    exit 1
fi
echo "Built $wheel"
