//@ pragma Env QT_QUICK_BACKEND=software
// The Waybar bar in Quickshell (.claude/QUICKSHELL.md, part 2). Runs beside Waybar:
//   qs -p ~/.config/quickshell/bar
import Quickshell

ShellRoot {
  Variants {
    model: Quickshell.screens
    delegate: Bar {
      required property var modelData
      screen: modelData
    }
  }
}
