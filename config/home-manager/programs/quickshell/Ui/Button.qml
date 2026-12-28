// Stand-in for Omarchy's qs.Ui Button. Not an AbstractButton: callers set `background`
// to a colour.
import QtQuick
import QtQuick.Controls as QQC
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: root

  property string text: ""
  property string iconText: ""
  property string tooltipText: ""
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property var background: undefined
  property bool active: false
  property bool selected: false
  property bool focusable: false
  property bool leftAlign: false
  property int fontSize: Style.font.body
  property int horizontalPadding: Style.spacing.controlPaddingX
  property int verticalPadding: Style.spacing.xs
  readonly property bool hovered: mouse.containsMouse
  readonly property bool hot: hovered || activeFocus

  signal clicked()

  implicitWidth: row.implicitWidth + 2 * horizontalPadding
  implicitHeight: Math.max(Style.spacing.controlHeight, row.implicitHeight + 2 * verticalPadding)
  radius: Style.cornerRadius
  color: active || selected ? Style.selectedFillFor(foreground, accent)
    : hovered ? Style.hoverFillFor(foreground, accent)
    : background !== undefined ? background : "transparent"
  border.color: accent
  border.width: activeFocus ? 1 : 0
  opacity: enabled ? 1 : 0.5
  activeFocusOnTab: focusable

  Keys.onPressed: function(event) {
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
      root.clicked()
      event.accepted = true
    }
  }

  Row {
    id: row
    anchors.verticalCenter: parent.verticalCenter
    x: root.leftAlign ? root.horizontalPadding : (parent.width - width) / 2
    spacing: Style.spacing.sm

    Text {
      visible: root.iconText !== ""
      text: root.iconText
      color: root.active ? root.accent : root.foreground
      font.family: Style.font.family
      font.pixelSize: root.fontSize
    }
    Text {
      visible: root.text !== ""
      text: root.text
      textFormat: Text.PlainText
      width: root.leftAlign ? Math.min(implicitWidth, root.width - 2 * root.horizontalPadding) : implicitWidth
      elide: Text.ElideRight
      color: root.foreground
      font.family: Style.font.family
      font.pixelSize: root.fontSize
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }

  QQC.ToolTip.visible: tooltipText !== "" && hovered
  QQC.ToolTip.text: tooltipText
  QQC.ToolTip.delay: 500
}
