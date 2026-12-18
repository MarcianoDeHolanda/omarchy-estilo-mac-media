import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

Row {
  id: root
  property bool reacting: false

  readonly property int bandCount: 10
  property var levels: []
  spacing: Style.space(2)

  onReactingChanged: if (!reacting) levels = []

  Process {
    command: ["/usr/bin/python3", Qt.resolvedUrl("spectrum.py").toString().replace(/^file:\/\//, "")]
    running: root.reacting
    stdout: SplitParser {
      onRead: function(line) {
        if (!root.reacting || line.length > 128) return
        try {
          const values = JSON.parse(line)
          if (Array.isArray(values) && values.length === root.bandCount) root.levels = values
        } catch (_) {}
      }
    }
    onExited: root.levels = []
  }

  Repeater {
    model: root.bandCount

    delegate: Rectangle {
      required property int index
      readonly property real level: Math.min(1, Math.max(0, Number(root.levels[index]) || 0))

      anchors.verticalCenter: parent.verticalCenter
      width: Math.max(2, Style.space(3))
      height: Style.space(3 + 21 * level)
      radius: width / 2
      color: Commons.Color.accent
      opacity: 0.28 + level * 0.72

      Behavior on height { NumberAnimation { duration: Style.duration(85); easing.type: Easing.OutCubic } }
      Behavior on opacity { NumberAnimation { duration: Style.duration(85) } }
    }
  }
}
