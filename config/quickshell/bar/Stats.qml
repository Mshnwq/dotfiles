pragma Singleton
// Everything that is polled, once for all screens. Reuses the Waybar scripts.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  readonly property string scripts: Quickshell.env("HOME") + "/.config/waybar/scripts/"
  property string disk: "--"
  property string diskTip: ""
  // Null while the bluetooth service is stopped. Polled, not Quickshell.Bluetooth: that
  // only looks for bluetoothd at startup, and it is usually started later.
  property var bluetooth: null
  property int cpu: 0
  property int memory: 0
  property string memoryTip: ""
  property var temperature: ({ text: "--", tooltip: "" })
  property var wifi: ({ text: "", tooltip: "" })
  property var keyboard: ({ text: "", tooltip: "" })
  property int brightness: 0
  property bool headphones: false
  property var minimized: ({ text: "", tooltip: "" })
  property var radio: null
  property string mpdState: ""
  property string mpdTime: ""
  property string mpdTip: ""

  property var lastCpu: null

  // The scripts print Waybar JSON; the text may carry a pango span.
  function waybarJson(output) {
    try {
      var value = JSON.parse(output.replace(/\n/g, "\\n").replace(/\\n$/, ""))
      value.hot = /#f38ba8/.test(value.text)
      value.text = String(value.text || "").replace(/<[^>]*>/g, "")
      return value
    } catch (e) { return { text: "", tooltip: "" } }
  }
  function refreshKeyboard() { keyboardPoll.refresh() }
  // Waybar's scripts, so the notifications stay. Scrolls that arrive while one runs are dropped.
  function changeBrightness(step) {
    if (brightnessSet.running) return
    brightnessSet.command = ["bash", scripts + "brightness-control.sh", "-o", step > 0 ? "i" : "d"]
    brightnessSet.running = true
  }
  function changeVolume(step) {
    Quickshell.execDetached(["bash", scripts + "volume-control.sh", step > 0 ? "--inc" : "--dec"])
  }
  Process {
    id: brightnessSet
    onExited: brightnessPoll.refresh()
  }

  Poll {
    command: ["df", "-P", "-B1", "/sysroot"]
    interval: 30000
    onParsed: function(out) {
      var f = (out.trim().split("\n")[1] || "").split(/\s+/)
      if (f.length < 5) return
      // Waybar's figure: used over the whole size, rounded down.
      var percent = Math.floor(100 * Number(f[2]) / Number(f[1]))
      var gib = function(n) { return (Number(n) / 1073741824).toFixed(1) + "GiB" }
      root.disk = percent + "%"
      root.diskTip = gib(f[2]) + " used out of " + gib(f[1]) + " on /sysroot (" + percent + "%)"
    }
  }
  Poll {
    command: ["cat", "/proc/stat", "/proc/meminfo"]
    onParsed: function(out) {
      var f = out.split("\n")[0].trim().split(/\s+/).slice(1, 9).map(Number)
      var idle = f[3] + f[4]
      var total = f.reduce(function(a, b) { return a + b }, 0)
      if (root.lastCpu)
        root.cpu = Math.round(100 * (1 - (idle - root.lastCpu.idle) / Math.max(1, total - root.lastCpu.total)))
      root.lastCpu = { idle: idle, total: total }
      var all = Number(out.match(/MemTotal:\s+(\d+)/)[1])
      var free = Number(out.match(/MemAvailable:\s+(\d+)/)[1])
      root.memory = Math.round(100 * (all - free) / all)
      root.memoryTip = "Memory Used: " + ((all - free) / 1048576).toFixed(1) + " GB / "
        + (all / 1048576).toFixed(1) + " GB"
    }
  }
  Poll {
    command: ["bash", root.scripts + "cpu-temp.sh"]
    onParsed: function(out) { root.temperature = root.waybarJson(out) }
  }
  Poll {
    command: ["bash", root.scripts + "wifi-status.sh"]
    onParsed: function(out) { root.wifi = root.waybarJson(out) }
  }
  Poll {
    id: keyboardPoll
    command: ["bash", root.scripts + "keyboard.sh"]
    interval: 5000
    onParsed: function(out) { root.keyboard = root.waybarJson(out) }
  }
  Poll {
    id: brightnessPoll
    command: ["brightnessctl", "-m"]
    interval: 3000
    onParsed: function(out) {
      var m = out.match(/(\d+)%/)
      if (m) root.brightness = Number(m[1])
    }
  }
  Poll {
    command: ["niflveil", "show"]
    interval: 2000
    onParsed: function(out) { root.minimized = root.waybarJson(out) }
  }
  Poll {
    command: ["bash", "-c", "command -v radio-atlas >/dev/null && radio-atlas waybar"]
    interval: 2000
    onParsed: function(out) { root.radio = out.trim() ? root.waybarJson(out) : null }
  }
  // The active port says headphones or speakers; the sink's name does not.
  Poll {
    command: ["bash", "-c", "d=$(pactl get-default-sink); pactl -f json list sinks | jq -r --arg d \"$d\" '.[]|select(.name==$d)|.active_port'"]
    onParsed: function(out) { root.headphones = /headphone|headset/i.test(out) }
  }
  // Waybar's mpd server and port first (.mpd.sh switches them), then the local default.
  Poll {
    interval: 1000
    command: ["bash", "-c", "c=$HOME/.config/waybar/config.jsonc; " +
      "h=$(sed -n 's/.*\"server\": *\"\\([^\"]*\\)\".*/\\1/p' $c); p=$(sed -n 's/.*\"port\": *\"\\([0-9]*\\)\".*/\\1/p' $c); " +
      "for a in \"-h ${h:-127.0.0.1} -p ${p:-6600}\" '-p 6600'; do " +
      "s=$(mpc $a status '%state%\\t%currenttime%/%totaltime%\\t%repeat% %random% %single% %consume%' 2>/dev/null) || continue; " +
      "printf '%s\\n' \"$s\"; mpc $a current -f '%title%\\n%album%\\n%artist%'; break; done"]
    onParsed: function(out) {
      var lines = out.split("\n")
      var parts = lines[0].split("\t")
      var up = parts.length > 2
      root.mpdState = up ? parts[0] : ""
      root.mpdTime = up ? parts[1].replace(/\b(\d):/g, "0$1:") : ""
      if (!up) { root.mpdTip = "MPD (disconnected)"; return }
      // repeat, random, single, consume, as in Waybar's *-icons.
      var codes = [0xF0B6, 0xF074, 0xF01E, 0xF0BAF]
      var flags = parts[2].split(" ").map(function(v, i) { return v === "on" ? String.fromCodePoint(codes[i]) : "" })
      root.mpdTip = [lines[1], lines[2] || "N/A", lines[3] || "N/A", flags.join(" ").trim()].join("\n").trim()
    }
  }
  Poll {
    command: ["bash", "-c", "systemctl is-active -q bluetooth || exit 0; " +
      "busctl --system --timeout=2 --json=short call org.bluez / org.freedesktop.DBus.ObjectManager GetManagedObjects | " +
      "jq -c '[.data[0][]] as $o | select(any($o[]; has(\"org.bluez.Adapter1\"))) | " +
      "{on: any($o[]; .\"org.bluez.Adapter1\".Powered.data == true), " +
      "devices: [$o[] | select(.\"org.bluez.Device1\".Connected.data == true) | " +
      "{name: .\"org.bluez.Device1\".Alias.data, battery: .\"org.bluez.Battery1\".Percentage.data}]}'"]
    interval: 3000
    onParsed: function(out) {
      try { root.bluetooth = JSON.parse(out) } catch (e) { root.bluetooth = null }
    }
  }
}
