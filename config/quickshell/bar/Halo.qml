// CSS `text-shadow: 0 0 2px`: faint copies of the text around itself. Put it just before
// the Text it shadows, as a sibling.
import QtQuick

Item {
  id: root

  property Text source
  property real strength: 0.035

  x: source.x
  y: source.y

  Repeater {
    model: 24
    delegate: Text {
      required property int index
      // Three rings of eight.
      readonly property real reach: 0.7 + Math.floor(index / 8) * 0.8
      x: reach * Math.cos(index * Math.PI / 4)
      y: reach * Math.sin(index * Math.PI / 4)
      text: root.source.text
      font: root.source.font
      color: Qt.rgba(0, 0, 0, root.strength)
    }
  }
}
