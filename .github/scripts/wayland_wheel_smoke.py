"""Check the Wayland component shipped in an installed Linux wheel.

``load`` resolves every component symbol against the system libwayland.
``editor`` also opens an editor window on the compositor in WAYLAND_DISPLAY.
"""

import sys
import sysconfig
from pathlib import Path

from pyaudiohost.backends import _wayland


def main(mode):
    installed = Path(sysconfig.get_path("purelib")).resolve()
    if installed not in _wayland._LIBRARY_PATH.resolve().parents:
        raise SystemExit(
            f"Component is not loaded from the installed wheel: {_wayland._LIBRARY_PATH}"
        )
    lib = _wayland.library()
    if mode == "load":
        return
    window = _wayland.NativeWindow("Editor", 320, 180)
    display = lib.pah_wl_connect()
    try:
        if not display or not window.proxy(display, 0):
            raise SystemExit("The editor surface is unavailable to a plug-in connection")
        window.resize(480, 240)
        for _ in range(50):
            window.pump()
        if not window.open or window.size != (480, 240):
            raise SystemExit(f"Unexpected editor state: open={window.open}, size={window.size}")
    finally:
        if display and lib.pah_wl_disconnect(display) != 0:
            raise SystemExit("The plug-in connection did not close")
        window.close()


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "load")
