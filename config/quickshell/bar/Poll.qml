// Run a command every `interval` ms and hand its output to `parsed`.
import QtQuick
import Quickshell.Io

Item {
  id: root

  property var command: []
  property int interval: 5000
  signal parsed(string output)
  function refresh() { if (!process.running) process.running = true }
  visible: false

  Process {
    id: process
    command: root.command
    stdout: StdioCollector { onStreamFinished: root.parsed(text) }
  }
  Timer {
    interval: root.interval
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }
}
