pragma Singleton
// Stand-in for Omarchy's qs.Commons Color, fed by pywal's colors.json (reloads on change).
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  property var wal: ({})
  readonly property color background: wal.special ? wal.special.background : "#101014"
  readonly property color foreground: wal.special ? wal.special.foreground : "#d0d0d0"
  readonly property color accent: wal.colors ? wal.colors.color6 : "#7a9ec2"
  readonly property color urgent: "#e06c75"
  readonly property QtObject menu: QtObject {
    readonly property color background: root.background
    readonly property color text: root.foreground
    readonly property color border: root.accent
  }

  FileView {
    path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/wal/colors.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { root.wal = JSON.parse(text()) } catch (error) { console.warn("wal colours:", error) }
    }
  }
}
