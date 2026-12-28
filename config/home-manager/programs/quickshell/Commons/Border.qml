pragma Singleton
// Stand-in for Omarchy's qs.Commons Border: a spec is { color, width }.
import QtQuick
import Quickshell

Singleton {
  function flat(color, width) { return { color: color, width: width } }
  function none() { return flat("transparent", 0) }
  function controlSpec(state, foreground, accent) {
    if (state === "focus") return flat(accent, 1)
    return flat(Qt.rgba(foreground.r, foreground.g, foreground.b, state === "hover-cursor" ? 0.35 : 0.18), 1)
  }
  function left(spec) { return spec.width }
  function right(spec) { return spec.width }
  function top(spec) { return spec.width }
  function bottom(spec) { return spec.width }
}
