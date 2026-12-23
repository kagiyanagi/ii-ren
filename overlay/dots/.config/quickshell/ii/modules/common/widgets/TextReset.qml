import QtQuick

// Empties a text without cutting the binding that is to fill it later, as an assignment would.
// See StyledText.
PropertyAction {
    property: "text"
    value: ""
}
