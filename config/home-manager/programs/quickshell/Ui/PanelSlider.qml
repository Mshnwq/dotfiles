import QtQuick

Item {
  id: root

  property real minimum: 0
  property real maximum: 100
  property real step: 1
  property bool integer: false
  property real value: 0
  property color trackColor: "gray"
  property color fillColor: "white"
  property color knobColor: "white"
  property color tickColor: "black"
  readonly property int knobSize: 12
  readonly property bool _hot: mouse.containsMouse || mouse.pressed
  property real dragValue: 0
  readonly property real liveValue: mouse.pressed ? dragValue : value
  readonly property real progress: maximum > minimum ? (liveValue - minimum) / (maximum - minimum) : 0

  signal moved(real nextValue)
  signal rightClicked()

  implicitHeight: 20
  implicitWidth: 120
  opacity: enabled ? 1 : 0.5

  function set(next) {
    next = Math.max(minimum, Math.min(maximum, next))
    if (integer) next = Math.round(next)
    dragValue = next
    moved(next)
  }

  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    width: parent.width
    height: 4
    radius: 2
    color: root.trackColor
    Rectangle { width: parent.width * root.progress; height: parent.height; radius: 2; color: root.fillColor }
  }
  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    x: (parent.width - width) * root.progress
    width: root.knobSize
    height: width
    radius: width / 2
    color: root.knobColor
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    function at(x) { return root.minimum + (x / width) * (root.maximum - root.minimum) }
    onPressed: function(event) {
      if (event.button === Qt.RightButton) root.rightClicked()
      else root.set(at(event.x))
    }
    onPositionChanged: function(event) {
      if (pressedButtons & Qt.LeftButton) root.set(at(event.x))
    }
    onWheel: function(event) { root.set(root.value + (event.angleDelta.y > 0 ? 5 : -5) * root.step) }
  }
}
