// The active workspace's box and its shadow, on a Canvas: the software renderer snaps a
// Rectangle to whole logical pixels (1.5 screen pixels), too coarse to match Waybar.
import QtQuick

Canvas {
  id: root

  property color fill: "gray"
  // The box, in the parent's coordinates.
  property real boxX: 0.5
  property real boxY: -0.33
  property real boxWidth: parent.width - 1
  property real boxHeight: 18
  property real radius: 8
  property real strength: 0.8
  readonly property int reach: 6

  x: -reach
  y: -reach
  width: parent.width + 2 * reach
  height: parent.height + 2 * reach

  onFillChanged: requestPaint()
  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    function box() {
      ctx.beginPath()
      ctx.roundedRect(reach + boxX, reach + boxY, boxWidth, boxHeight, radius, radius)
      ctx.fill()
    }
    ctx.shadowColor = Qt.rgba(0, 0, 0, strength)
    ctx.shadowBlur = 3
    ctx.fillStyle = Qt.rgba(0, 0, 0, strength)
    box()
    // Keep only the shadow, then lay the box over it.
    ctx.shadowColor = "transparent"
    ctx.globalCompositeOperation = "destination-out"
    ctx.fillStyle = "black"
    box()
    ctx.globalCompositeOperation = "source-over"
    ctx.fillStyle = fill
    box()
  }
}
