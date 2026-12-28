pragma Singleton
// Stand-in for Omarchy's qs.Commons Style.
import QtQuick
import Quickshell

Singleton {
  id: root

  readonly property int cornerRadius: 8
  function space(value) { return Math.round(value) }

  readonly property QtObject spacing: QtObject {
    readonly property int xxs: 2
    readonly property int xs: 4
    readonly property int sm: 8
    readonly property int md: 12
    readonly property int panelPadding: 16
    readonly property int controlHeight: 30
    readonly property int controlPaddingX: 10
    readonly property int inputPaddingY: 6
  }
  readonly property QtObject font: QtObject {
    readonly property string family: "JetBrainsMono Nerd Font"
    readonly property string menuFamily: family
    readonly property int caption: 11
    readonly property int bodySmall: 12
    readonly property int body: 13
    readonly property int heading: 16
  }

  function tint(color, alpha) { return Qt.rgba(color.r, color.g, color.b, alpha) }
  function hoverFillFor(foreground, accent) { return tint(foreground, 0.08) }
  function selectedFillFor(foreground, accent) { return tint(accent, 0.28) }
  function selectionFillFor(foreground, accent) { return tint(accent, 0.45) }
  function controlFill(focused, hovered, foreground, accent) {
    return focused ? tint(accent, 0.16) : tint(foreground, hovered ? 0.1 : 0.05)
  }
}
