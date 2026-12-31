pragma Singleton
import QtQuick

/** The greeter's windows are Qt's own: what asks for this one's scale is told it instead. */
QtObject {
    readonly property var window: null
}
