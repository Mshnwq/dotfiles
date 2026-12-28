// Hosts Omarchy's Radio Atlas panel (plugins/radioatlas, unmodified) outside omarchy-shell.
import QtQuick
import Quickshell
import Quickshell.Io
import "plugins/radioatlas"

ShellRoot {
  RadioAtlas {
    id: atlas
    shell: QtObject { function hide(id) {} }
    manifest: ({ id: "akshar.radio-atlas" })
  }

  IpcHandler {
    target: "radio"
    function toggle(): void {
      if (atlas.opened) atlas.dismiss()
      else atlas.open("{}")
    }
    function random(): void { atlas.open(JSON.stringify({ action: "random" })) }
  }
}
