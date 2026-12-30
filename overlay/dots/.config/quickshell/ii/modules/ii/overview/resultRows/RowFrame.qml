import QtQuick

// A result's place in the list, for a row on loan; see `rowStock` in SearchWidget.
Item {
    id: root

    required property var host
    required property var rowDelegate
    required property var results
    required property var searchField

    property Item row: null
    implicitHeight: root.row?.implicitHeight ?? 0

    function clicked(): bool {
        root.row.clicked();
        return true;
    }

    function resetTransientState(): void {
        root.row.resetTransientState();
    }

    Component.onCompleted: root.row = root.results.stock.lend(root.rowDelegate, root)
    Component.onDestruction: {
        if (root.row)
            root.results?.stock?.takeBack(root.row);
    }
}
