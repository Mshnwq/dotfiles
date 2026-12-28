// One bar module: a text on a background, with click, scroll and tooltip.
import QtQuick

Rectangle {
  id: root

  property string text: ""
  property string tip: ""
  property color foreground: Theme.moduleFg
  property color background: "transparent"
  property color hoverBackground: background
  property int pad: 4
  property int padLeft: pad
  property int padRight: pad
  // Waybar's min-length: the text gets room for this many characters.
  property int minChars: 0
  // Clickable modules get the pointer cursor and dim on hover.
  property bool clickable: false
  property alias label: label
  property var bar
  signal clicked(int button)
  signal scrolled(int step)

  // Even, so segment edges land on whole pixels at scale 1.5.
  implicitWidth: 2 * Math.ceil((Math.max(label.implicitWidth, minChars * 6) + padLeft + padRight) / 2)
  implicitHeight: Theme.inner
  color: mouse.containsMouse ? hoverBackground : background

  // A raised pill with a soft edge: the distro and power buttons.
  property bool raised: false
  Glow { visible: root.raised; radius: root.radius }

  Halo { visible: root.raised; source: label }

  Label {
    id: label
    x: root.padLeft + (root.width - root.padLeft - root.padRight - width) / 2
    anchors.verticalCenter: parent.verticalCenter
    text: root.text
    color: mouse.containsMouse && root.clickable ? Theme.hoverFg : root.foreground
  }

  MouseArea {
    id: mouse
    // A touchpad sends many small deltas: one step per wheel notch's worth.
    property int travel: 0
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: function(event) { root.clicked(event.button) }
    onWheel: function(event) {
      travel += event.angleDelta.y !== 0 ? event.angleDelta.y : event.pixelDelta.y * 4
      while (Math.abs(travel) >= 120) {
        var step = travel > 0 ? 1 : -1
        travel -= step * 120
        root.scrolled(step)
      }
    }
    onContainsMouseChanged: if (root.bar) root.bar.showTip(containsMouse ? root : null)
  }
}
