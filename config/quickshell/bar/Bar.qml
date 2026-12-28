import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets
import "Rewrite.js" as Rewrite

PanelWindow {
  id: bar

  anchors { top: true; left: true; right: true }
  implicitHeight: Theme.height
  color: Theme.shadow
  WlrLayershell.namespace: "quickshell-bar"

  property Item tipItem: null
  // Characters the window title may take, icon included.
  readonly property int titleLength: 31
  function showTip(item) { tipItem = item }
  function run(command) { Quickshell.execDetached(["bash", "-c", command]) }
  function open(args) { run("~/.local/bin/OpenApps " + args) }
  function icon(code) { return String.fromCodePoint(code) }
  function pick(codes, percent) {
    return icon(codes[Math.min(codes.length - 1, Math.floor(percent / 100 * codes.length))])
  }
  function esc(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
  // Cut the finished title, icon included, as Waybar does. Tags take no room; an entity
  // or a surrogate pair is one character.
  function clip(markup) {
    var tokens = markup.match(/<[^>]*>|&#?\w+;|[\uD800-\uDBFF][\uDC00-\uDFFF]|[\s\S]/g) || []
    var isTag = function(t) { return t.length > 1 && t[0] === "<" }
    if (tokens.filter(function(t) { return !isTag(t) }).length <= titleLength) return markup
    var kept = [], closing = [], seen = 0
    tokens.forEach(function(t) {
      if (seen < titleLength - 1) {
        kept.push(t)
        if (!isTag(t)) seen++
      } else if (t.indexOf("</") === 0) closing.push(t)
    })
    while (kept.length && /^(\s|&nbsp;)$/.test(kept[kept.length - 1])) kept.pop()
    return kept.join("") + "…" + closing.join("")
  }
  function windowTitle(title) {
    // Waybar tries its rules in the sorted order of their patterns, so "(.*) — Mozilla
    // Firefox" wins over "(.*)Mozilla Firefox". A new tab reads "Firefox".
    var patterns = Object.keys(Rewrite.rules).sort()
    if (/^New Tab — Mozilla Firefox$/.test(title)) title = "Mozilla Firefox"
    // YouTube and others put invisible direction marks in titles.
    title = title.replace(/[\u200b-\u200f\u2066-\u2069]/g, "")
    for (var i = 0; i < patterns.length; i++) {
      var pattern = patterns[i]
      var match = title.match(new RegExp("^(?:" + pattern + ")$"))
      if (!match) continue
      return clip(Rewrite.rules[pattern]
        .replace(/<span foreground='([^']*)'>/g, "<font color='$1'>").replace(/<\/span>/g, "</font>")
        .replace(/ (?![^<]*>)/g, "&nbsp;")
        .replace(/\$(\d)/g, function(_, n) { return bar.esc(match[n] || "") }))
    }
    return clip(esc(title))
  }

  Rectangle {
    anchors.fill: parent
    anchors.margins: 2
    color: Theme.mainBg

    // ── left ──
    Row {
      id: left
      anchors.left: parent.left
      height: parent.height

      Item { width: 4; height: 1 }
      Module {
        bar: bar
        clickable: true
        background: Theme.power
        hoverBackground: Theme.hoverBg
        radius: 10
        raised: true
        padLeft: 12; padRight: 6
        // Waybar's margin-left, kept by the row's leading item.
        text: bar.icon(0xF359) + " "
        label.font.pixelSize: 15
        onClicked: function(b) { bar.open(b === Qt.RightButton ? "--execute" : "--menu") }
      }
      Arrow { shape: "notchLeft"; fill: Theme.battery }
      Module {
        readonly property var device: UPower.displayDevice
        readonly property int level: Math.round((device ? device.percentage : 0) * 100)
        readonly property bool charging: device && device.state === UPowerDeviceState.Charging
        function duration(s) { return s > 0 ? Math.floor(s / 3600) + " h " + Math.floor(s % 3600 / 60) + " min" : "" }
        bar: bar
        background: Theme.battery
        foreground: charging || level <= 20 ? Theme.hoverFg : Theme.moduleFg
        minChars: 6
        text: (charging ? bar.icon(0xF0E7)
          : bar.pick([0xF008E, 0xF007B, 0xF007C, 0xF007D, 0xF007E, 0xF007F, 0xF0080, 0xF0081, 0xF0082, 0xF0079], level))
          + " " + level + "%"
        tip: device ? (charging ? "Charging: " + duration(device.timeToFull) : "Discharging: " + duration(device.timeToEmpty)) : ""
      }
      Arrow { shape: "right"; fill: Theme.battery; color: Theme.date }
      Module {
        bar: bar; background: Theme.date; padLeft: 4; padRight: 0; minChars: 5
        clickable: true
        onClicked: bar.open("--disk")
        text: bar.icon(0xF0C7) + " " + Stats.disk
        tip: Stats.diskTip
      }
      Module { bar: bar; background: Theme.date; minChars: 5; padLeft: 6; text: bar.icon(0xF035B) + " " + Stats.cpu + "%" }
      Module {
        bar: bar
        background: Theme.date
        foreground: Stats.memory >= 75 ? Theme.hoverFg : Theme.moduleFg
        pad: 2
        minChars: 5
        text: bar.icon(Stats.memory >= 80 ? 0xF0026 : 0xF061A) + " " + Stats.memory + "%"
        tip: Stats.memoryTip
      }
      Arrow { shape: "right"; fill: Theme.date; color: Theme.tray }
      Module {
        bar: bar
        clickable: true
        background: Theme.tray
        foreground: Stats.temperature.hot ? "#f38ba8" : Theme.moduleFg
        pad: 1
        minChars: 8
        text: Stats.temperature.text
        tip: Stats.temperature.tooltip
        onClicked: bar.open("--cpu")
      }
      Arrow { shape: "right"; fill: Theme.tray; color: Theme.shadow }
      Arrow { shape: "right"; fill: Theme.shadow }
      Item { width: 4; height: 1 }
      Label {
        height: parent.height
        leftPadding: 4
        width: 2 * Math.ceil(implicitWidth / 2)
        font.bold: false
        color: Theme.activeBg
        textFormat: Text.StyledText
        text: bar.windowTitle(ToplevelManager.activeToplevel ? ToplevelManager.activeToplevel.title : "")
      }
    }

    // ── centre ──
    // Only the workspaces are centred, so the tray never shifts them.
    Row {
      id: centre
      x: 2 * Math.round((parent.width - width) / 4)
      height: parent.height

      Arrow { shape: "left"; fill: Theme.shadow; shade: 0.5 }
      Arrow { shape: "left"; fill: Theme.workspaces; color: Theme.shadow }
      Rectangle {
        color: Theme.workspaces
        height: parent.height
        width: 2 * Math.ceil(dots.width / 2) + 12
        Row {
          id: dots
          anchors.centerIn: parent
          spacing: 10
          Repeater {
            // 1-6 always, plus any higher one that exists
            model: {
              var ids = [1, 2, 3, 4, 5, 6]
              Hyprland.workspaces.values.forEach(function(w) { if (w.id > 6) ids.push(w.id) })
              return ids.sort(function(a, b) { return a - b })
            }
            delegate: Rectangle {
              id: dot
              required property int modelData
              readonly property bool active: Hyprland.focusedWorkspace !== null
                && Hyprland.focusedWorkspace.id === modelData
              readonly property bool used: Hyprland.workspaces.values.some(function(w) {
                return w.id === dot.modelData && w.toplevels.values.length > 0
              })
              width: 22
              height: Theme.inner - 2
              radius: 8
              color: "transparent"
              ActiveBox {
                visible: dot.active
                fill: Theme.activeBg
              }
              Halo { visible: dot.active; source: dotLabel }
              Label {
                id: dotLabel
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 0.67
                text: bar.icon(dot.active ? 0xF192 : 0xF111)
                color: dot.active ? Theme.activeFg : dot.used ? Theme.hoverFg : Theme.moduleFg
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Hyprland.dispatch("hl.dsp.focus({ workspace = " + dot.modelData + " })")
              }
            }
          }
        }
      }
      Arrow { shape: "right"; fill: Theme.workspaces; color: Theme.shadow }
      Arrow { shape: "right"; fill: Theme.shadow }
    }
    Row {
      anchors.left: centre.right
      height: parent.height

      Module {
        bar: bar
        clickable: true
        visible: Stats.minimized.text !== ""
        foreground: Theme.activeBg
        padLeft: 2; padRight: 0
        minChars: 3
        text: Stats.minimized.text
        tip: Stats.minimized.tooltip || ""
        onClicked: bar.run("niflveil restore-last")
      }
      Row {
        height: parent.height
        spacing: 10
        leftPadding: 6
        Repeater {
          model: SystemTray.items
          delegate: MouseArea {
            id: trayItem
            required property var modelData
            width: 16
            height: Theme.inner
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: function(event) {
              if (event.button === Qt.MiddleButton) modelData.secondaryActivate()
              else if (event.button === Qt.LeftButton && !modelData.onlyMenu) modelData.activate()
              else if (modelData.hasMenu) {
                var p = trayItem.mapToItem(null, 0, trayItem.height)
                modelData.display(bar, p.x, p.y)
              }
            }
            IconImage { anchors.centerIn: parent; implicitSize: 16; source: trayItem.modelData.icon }
          }
        }
      }
    }

    // ── right ──
    Row {
      anchors.right: parent.right
      height: parent.height

      Arrow { shape: "left"; fill: Theme.shadow; shade: 0.5 }
      Module {
        bar: bar
        clickable: true
        background: Theme.shadow
        foreground: Theme.activeBg
        padLeft: 0; padRight: 0
        text: Stats.mpdState === "playing" || Stats.mpdState === "paused"
          ? " " + Stats.mpdTime + " " + bar.icon(Stats.mpdState === "playing" ? 0xF04B : 0xF04C) + " " + bar.icon(0xF001) + " "
          : bar.icon(0xF075B) + " "
        tip: Stats.mpdTip
        onClicked: function(b) {
          if (b === Qt.RightButton) bar.run("~/.local/bin/executer/.mpd.sh")
          else bar.open("--music")
        }
      }
      Arrow { shape: "left"; fill: Theme.pulse; color: Theme.shadow }
      Module {
        bar: bar
        clickable: true
        visible: Stats.radio !== null
        background: Theme.pulse
        padLeft: 5; padRight: 3
        foreground: Stats.radio && Stats.radio.class === "playing" ? Theme.hoverFg : Theme.moduleFg
        text: bar.icon(0xF0AC)
        tip: Stats.radio ? Stats.radio.tooltip : ""
        onClicked: function(b) {
          bar.run("radio-atlas " + (b === Qt.RightButton ? "stop-resume" : b === Qt.MiddleButton ? "random" : "toggle"))
        }
        onScrolled: function(step) { bar.run("radio-atlas volume-" + (step > 0 ? "up" : "down")) }
      }
      // Waybar's bluetooth module. It is there while the bluetooth service runs
      // (daemons.sh --bluetooth start|stop), so nothing has to switch it on.
      Module {
        readonly property var state: Stats.bluetooth
        readonly property var connected: state ? state.devices : []
        bar: bar
        clickable: true
        visible: state !== null
        background: Theme.pulse
        padLeft: 4; padRight: 5
        text: bar.icon(connected.length ? 0xF00B1 : 0xF00B2)
        tip: !state || !state.on ? "Bluetooth Disabled"
          : !connected.length ? "0 connected"
          : connected.map(function(d) {
              return d.battery === null ? d.name : ":: " + d.name + ": " + bar.icon(0xF12A3) + " " + d.battery + "%"
            }).join("\n")
        onClicked: function(b) {
          if (b === Qt.RightButton) bar.run("kitty --title " + bar.icon(0xF00AF) + "'  Bluetooth TUI' bash -c bluetui")
          else bar.open("--bluetooth")
        }
      }
      Module {
        bar: bar
        clickable: true
        background: Theme.pulse
        padLeft: 5; padRight: 8
        text: Stats.wifi.text
        tip: Stats.wifi.tooltip
        onClicked: bar.open("--netmanager")
      }
      Module {
        bar: bar
        clickable: true
        background: Theme.pulse
        padLeft: 0; padRight: 5
        text: Stats.keyboard.text
        tip: Stats.keyboard.tooltip
        onClicked: bar.open("--keyboard")
      }
      Arrow { shape: "left"; fill: Theme.backlight; color: Theme.pulse }
      Module {
        readonly property var sink: Pipewire.defaultAudioSink
        readonly property var audio: sink ? sink.audio : null
        readonly property int volume: audio ? Math.round(audio.volume * 100) : 0
        PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
        bar: bar
        clickable: true
        background: Theme.backlight
        padLeft: 1; padRight: 3
        minChars: 5
        text: (audio && audio.muted ? bar.icon(0xF075F)
          : Stats.headphones ? bar.icon(0xF02CB)
          : bar.pick([0xF057F, 0xF0580, 0xF057E], volume)) + " " + volume + "%"
        tip: sink ? "Device: " + sink.description : ""
        onClicked: function(b) {
          if (b === Qt.LeftButton) bar.run("~/.config/quickshell/bar/scripts/volume-control.sh --mute")
          else bar.open(b === Qt.MiddleButton ? "--soundmixer" : "--soundcontrol")
        }
        onScrolled: function(step) { Stats.changeVolume(step) }
      }
      Module {
        bar: bar
        clickable: true
        background: Theme.backlight
        minChars: 6
        text: bar.pick([0xE39B, 0xE3C8, 0xE3CA, 0xE3CD, 0xE3CE, 0xE3CF, 0xE3D1, 0xE3D3, 0xE38D], Stats.brightness)
          + " " + Stats.brightness + "%"
        onClicked: bar.run("hyprctl hyprsunset identity")
        onScrolled: function(step) { Stats.changeBrightness(step) }
      }
      Arrow { shape: "left"; fill: Theme.time; color: Theme.backlight }
      Module {
        id: clock
        property bool showDate: false
        SystemClock { id: now; precision: SystemClock.Minutes }
        bar: bar
        clickable: true
        background: Theme.time
        minChars: 10
        text: showDate ? bar.icon(0xF0E17) + " " + Qt.formatDate(now.date, "MM-dd")
          : bar.icon(0xF017) + " " + Qt.formatTime(now.date, "hh:mm AP")
        tip: calendar(now.date)
        onClicked: showDate = !showDate

        function calendar(date) {
          var year = date.getFullYear(), month = date.getMonth()
          var days = new Date(year, month + 1, 0).getDate()
          var line = "   ".repeat(new Date(year, month, 1).getDay())
          var lines = [Qt.formatDate(date, "MMMM yyyy"), "Su Mo Tu We Th Fr Sa"]
          for (var d = 1; d <= days; d++) {
            var cell = String(d).padStart(2, " ")
            line += (d === date.getDate() ? "[" + cell.trim() + "]" : cell) + " "
            if (new Date(year, month, d).getDay() === 6 || d === days) { lines.push(line); line = "" }
          }
          return lines.join("\n")
        }
      }
      Arrow { shape: "notchRight"; fill: Theme.time }
      Module {
        bar: bar
        clickable: true
        background: Theme.power
        hoverBackground: Theme.hoverBg
        radius: 10
        raised: true
        padLeft: 10; padRight: 6
        text: bar.icon(0xF011) + " "
        onClicked: bar.run("~/.local/bin/PowerMenu")
      }
      Item { width: 4; height: 1 }
    }
  }

  PopupWindow {
    visible: bar.tipItem !== null && bar.tipItem.tip !== ""
    anchor.window: bar
    anchor.rect.x: bar.tipItem ? bar.tipItem.mapToItem(null, bar.tipItem.width / 2, 0).x - width / 2 : 0
    anchor.rect.y: Theme.height + 2
    implicitWidth: tipText.implicitWidth + 16
    implicitHeight: tipText.implicitHeight + 10
    color: "transparent"

    Rectangle {
      anchors.fill: parent
      color: Theme.mainBg
      border.color: Theme.shadow
      border.width: 1
      radius: 8
      Label {
        id: tipText
        anchors.centerIn: parent
        font.bold: false
        color: Theme.activeBg
        text: bar.tipItem ? bar.tipItem.tip : ""
      }
    }
  }
}
