// Powerline separator, shaped and shadowed like Waybar's custom/left*, right* and *in*
// glyphs. Drawn rather than typed: a glyph stops short of its cell and leaves a seam.
// `color` is the background, `fill` the shape. Widths are even so edges land on whole
// pixels at scale 1.5.
import QtQuick

Rectangle {
  id: root

  property string shape: "right"
  property color fill: "white"
  property int padLeft: shape === "left" ? 2 : 0
  property int padRight: shape === "right" ? 2 : 0
  property real shade: shape === "right" ? 0.35 : shape === "left" ? 0.4 : 0

  implicitWidth: 10 + padLeft + padRight
  implicitHeight: Theme.inner
  color: "transparent"

  Canvas {
    id: canvas
    // A left arrow's shadow spills onto the segment before it instead of being cut off.
    readonly property int spill: root.shape === "left" ? 4 : 0
    x: -spill
    width: parent.width + spill
    height: parent.height
    onPaint: {
      var ctx = getContext("2d"), w = root.width, h = height, a = root.padLeft, b = w - root.padRight
      // The flat edges run one pixel past the item, so nothing shows through them.
      var points = ({
        right: [[-1, 0], [a, 0], [b, h / 2], [a, h], [-1, h]],
        left: [[w + 1, 0], [b, 0], [a, h / 2], [b, h], [w + 1, h]],
        notchLeft: [[-1, -1], [a, 0], [b - 1, h / 2], [a, h], [-1, h + 1], [w + 1, h + 1], [w + 1, -1]],
        notchRight: [[w + 1, -1], [b, 0], [a + 1, h / 2], [b, h], [w + 1, h + 1], [-1, h + 1], [-1, -1]]
      })[root.shape]
      if (root.shape.indexOf("notch") === 0)
        points = root.shape === "notchLeft"
          ? [[a, 0], [w + 1, 0], [w + 1, h], [a, h], [b - 1, h / 2]]
          : [[b, 0], [-1, 0], [-1, h], [b, h], [a + 1, h / 2]]
      ctx.reset()
      ctx.translate(spill, 0)
      if (root.shade > 0) {
        ctx.shadowColor = Qt.rgba(0, 0, 0, root.shade)
        ctx.shadowOffsetX = root.shape === "left" ? -2 : 2
        ctx.shadowBlur = 3
      }
      ctx.fillStyle = root.fill
      ctx.beginPath()
      ctx.moveTo(points[0][0], points[0][1])
      for (var i = 1; i < points.length; i++) ctx.lineTo(points[i][0], points[i][1])
      ctx.closePath()
      ctx.fill()
    }
    Connections {
      target: root
      function onFillChanged() { canvas.requestPaint() }
    }
  }
}
