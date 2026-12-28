pragma Singleton
// Roles from config/waybar/theme.css, fed by pywal's colors.json (reloads on change).
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  property var wal: ({})
  function c(n) { return wal.colors ? wal.colors["color" + n] : ["#101014", "#888888"][n === 0 ? 0 : 1] }
  function alpha(color, a) { var k = Qt.color(color); return Qt.rgba(k.r, k.g, k.b, a) }

  readonly property color mainBg: c(0)
  readonly property color mainFg: c(7)
  readonly property color shadow: Qt.darker(c(14), 5)
  readonly property color activeBg: c(3)
  readonly property color activeFg: c(15)
  readonly property color hoverBg: c(8)
  readonly property color hoverFg: alpha(c(7), 0.75)
  readonly property color moduleFg: c(0)
  readonly property color battery: c(8)
  readonly property color time: c(8)
  readonly property color date: c(9)
  readonly property color backlight: c(9)
  readonly property color tray: c(10)
  readonly property color pulse: c(10)
  readonly property color workspaces: c(10)
  readonly property color power: c(3)

  readonly property string font: "JetBrainsMono Nerd Font"
  readonly property int fontSize: 10
  readonly property int height: 24
  readonly property int inner: 20

  FileView {
    path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/wal/colors.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: { try { root.wal = JSON.parse(text()) } catch (e) { console.warn("wal:", e) } }
  }
}
