// CSS `box-shadow: 0 0 2px 1px`, blurred on a Canvas (no shader effects in the software
// renderer). Put it inside a rounded item: it draws behind it.
import QtQuick

Canvas {
  id: root

  property real radius: 0
  property real strength: 0.6
  readonly property int reach: 5

  x: -reach
  y: -reach
  width: parent.width + 2 * reach
  height: parent.height + 2 * reach
  z: -1

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    ctx.shadowColor = Qt.rgba(0, 0, 0, strength)
    ctx.shadowBlur = 5
    ctx.fillStyle = Qt.rgba(0, 0, 0, strength)
    var r = Math.min(radius, parent.height / 2)
    ctx.beginPath()
    ctx.roundedRect(reach, reach, parent.width, parent.height, r, r)
    ctx.fill()
    // Keep only the shadow: the black shape would fringe the item's anti-aliased edge.
    ctx.shadowColor = "transparent"
    ctx.globalCompositeOperation = "destination-out"
    ctx.fillStyle = "black"
    ctx.fill()
  }
}
