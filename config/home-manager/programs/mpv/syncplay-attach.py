# syncplay-attach.py -- syncplay client for an mpv that is already running.
#
#   syncplay-attach.py SOCKET START [syncplay options]
#
# SOCKET is that mpv's input-ipc-server, named PID.sock. START is the position a new room begins
# at, or "" to follow the room. Upstream can only drive an mpv it started, and
# opens the file itself; both are replaced here, the rest is stock syncplay.
import os
import runpy
import select
import shutil
import sys
import threading
import traceback
from pathlib import Path

SOCKET, START, *OPTIONS = sys.argv[1:]


def exit_with_mpv():
    """Syncplay blocks for up to 120 s on a reply that a closed mpv never sends,
    and the server stays up as long as we do. So do not leave it to syncplay."""
    try:
        select.select([os.pidfd_open(int(Path(SOCKET).stem))], [], [])
    except ProcessLookupError:
        pass
    os._exit(0)


threading.Thread(target=exit_with_mpv, daemon=True).start()

# The nix entry point: sets sys.path, and does nothing else unless it is main.
launcher = Path(shutil.which("syncplay")).resolve()
runpy.run_path(str(launcher.with_name(".syncplay-wrapped")), run_name="launcher")
sys.argv = ["syncplay", *OPTIONS]

from syncplay import client, ep_client
from syncplay.players.mpv import MpvPlayer
from syncplay.vendor.python_mpv_jsonipc import python_mpv_jsonipc as jsonipc


class RunningMpv:
    """Stands in for MPVProcess: options go to the open window, not a new one."""

    def __init__(self, ipc_socket, mpv_location=None, env=None, **options):
        try:
            mpv = jsonipc.MPVInter(ipc_socket)
            mpv.command("load-script", options.pop("script"))
            for name, value in options.items():
                if name != "input-terminal":
                    mpv.command("set_property", name, value)
            mpv.stop()
        except Exception:
            # Syncplay would carry on without a player.
            traceback.print_exc()
            os._exit(1)

    def stop(self):
        pass


def report_open_file(self):
    """Instead of loadfile: say what term-playing-msg says for a new file."""
    mpv = self._listener.mpvpipe
    path = mpv.command("get_property", "path")
    if "://" not in path:
        path = mpv.command("normalize-path", path)
    # No status goes to the server until the file is known (as after loadfile);
    # otherwise the first one is "0:00, playing" and moves everybody there.
    self._listener.setReadyToSend(False)
    # Until the room answers, syncplay takes 0:00 for its position and seeks there.
    room = self._client
    position = mpv.command("get_property", "time-pos") or 0.0
    room.getGlobalPosition = lambda: (
        position if room._lastGlobalUpdate is None else type(room).getGlobalPosition(room)
    )
    room._globalPosition, room._globalPaused = position, True
    self.setPaused(True)
    for line in (
        "<SyncplayUpdateFile>",
        "ANS_filename=" + mpv.command("get_property", "filename"),
        "ANS_length=" + str(mpv.command("get_property", "duration") or 0),
        "ANS_path=" + path,
        "</SyncplayUpdateFile>",
    ):
        self.reactor.callFromThread(self.lineReceived, line)
    self.reactor.callLater(0, self._client.initPlayer, self)


seeded = START == ""
joined = False
update_global_state = client.SyncplayClient.updateGlobalState


def update_from_room(self, position, paused, doSeek, setBy, messageAge):
    """A new room is at 0:00: move it to START instead of following it there."""
    global seeded, joined
    if not seeded:
        if abs(position - float(START)) < 1:
            seeded = True
        else:
            position = float(START)
            self._protocol.sendState(position, True, True, None, True)
    update_global_state(self, position, paused, doSeek, setBy, messageAge)
    if seeded and not joined and self._player and self.userlist.currentUser.file:
        joined = True
        self._player._listener.sendLine(["script-message-to", "syncplay", "joined"])


jsonipc.MPVProcess = RunningMpv
MpvPlayer._MpvPlayer__Listener._get_ipc_socket = lambda self: SOCKET
MpvPlayer._preparePlayer = report_open_file
client.SyncplayClient.updateGlobalState = update_from_room
# "not a known media directory" on every start; only matters for shared playlists
client.FileSwitchManager.notifyUserIfFileNotInMediaDirectory = lambda *_: None

ep_client.main()
