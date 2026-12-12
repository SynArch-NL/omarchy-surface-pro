import QtQuick
import qs.Commons
import qs.Commons as Commons

// Touch keyboard drawn inside the lock surface itself. While the session is
// locked Hyprland only shows ext-session-lock surfaces, so an external on-screen
// keyboard (wvkbd) can never appear there.
Item {
  id: kb

  signal typed(string ch)
  signal backspace()
  signal enter()

  property bool shifted: false
  property bool capsLock: false
  property bool symbols: false

  readonly property bool upper: shifted || capsLock
  readonly property real gap: 6
  readonly property real keyH: (height - gap * 5) / 4
  readonly property real unit: (width - gap * 11) / 10

  readonly property var letterRows: [
    ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
    ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
    ["z", "x", "c", "v", "b", "n", "m"]
  ]
  readonly property var symbolRows: [
    ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
    ["!", "@", "#", "$", "%", "&", "*", "(", ")"],
    ["-", "_", "=", "+", ".", ",", "?"]
  ]
  readonly property var symbolRowsShift: [
    ["~", "`", "^", "|", "\\", "/", "<", ">", "{", "}"],
    ["[", "]", ";", ":", "'", "\"", "€", "£", "§"],
    ["°", "¨", "´", "é", "ë", "ï", "ü"]
  ]
  readonly property var rows: symbols ? (shifted ? symbolRowsShift : symbolRows) : letterRows

  function press(ch) {
    kb.typed(!symbols && upper ? ch.toUpperCase() : ch)
    if (shifted && !capsLock) shifted = false
  }

  component Key: Rectangle {
    id: key
    property string label: ""
    property real units: 1
    property bool active: false
    signal tapped()
    width: kb.unit * units + kb.gap * (units - 1)
    height: kb.keyH
    radius: Style.cornerRadius
    color: area.pressed ? Commons.Color.lock.borderActive
         : active ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.12)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.18)

    Text {
      anchors.centerIn: parent
      text: key.label
      color: Commons.Color.lock.text
      font.family: Style.font.family
      font.pixelSize: Math.round(kb.keyH * 0.38)
    }
    MouseArea {
      id: area
      anchors.fill: parent
      onClicked: key.tapped()
    }
  }

  Rectangle {
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.55)
    radius: Style.cornerRadius
  }

  Column {
    anchors.fill: parent
    anchors.margins: kb.gap
    spacing: kb.gap

    // Row 1
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: kb.gap
      Repeater {
        model: kb.rows[0]
        Key { label: kb.symbols || !kb.upper ? modelData : modelData.toUpperCase(); onTapped: kb.press(modelData) }
      }
    }
    // Row 2
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: kb.gap
      Repeater {
        model: kb.rows[1]
        Key { label: kb.symbols || !kb.upper ? modelData : modelData.toUpperCase(); onTapped: kb.press(modelData) }
      }
    }
    // Row 3
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: kb.gap
      Key {
        units: 1.5
        label: kb.capsLock ? "⇪" : "⇧"
        active: kb.shifted || kb.capsLock
        onTapped: {
          if (kb.capsLock) { kb.capsLock = false; kb.shifted = false }
          else if (kb.shifted) { kb.capsLock = true }
          else kb.shifted = true
        }
      }
      Repeater {
        model: kb.rows[2]
        Key { label: kb.symbols || !kb.upper ? modelData : modelData.toUpperCase(); onTapped: kb.press(modelData) }
      }
      Key { units: 1.5; label: "⌫"; onTapped: kb.backspace() }
    }
    // Row 4
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: kb.gap
      Key {
        units: 2
        label: kb.symbols ? "abc" : "123"
        active: kb.symbols
        onTapped: { kb.symbols = !kb.symbols; kb.shifted = false; kb.capsLock = false }
      }
      Key { units: 5; label: "spatie"; onTapped: kb.press(" ") }
      Key { units: 3; label: "Ontgrendel ⏎"; onTapped: kb.enter() }
    }
  }
}
