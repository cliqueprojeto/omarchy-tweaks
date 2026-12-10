import QtQuick

// Omarchy 4.6 dropped ScreenMoveRemap from qs.Ui. This stand-in keeps the
// same interface so the dock loads; it never hides the dock.
QtObject {
  property var window: null
  readonly property bool remapping: false
}
