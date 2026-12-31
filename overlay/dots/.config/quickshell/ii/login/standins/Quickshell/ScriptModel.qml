import QtQuick

/** Quickshell's list model as far as a row of alike things needs it: it grows and shrinks at its end. */
ListModel {
    id: root
    property var values: []
    onValuesChanged: root.match()
    Component.onCompleted: root.match()
    function match(): void {
        const wanted = root.values?.length ?? 0;
        if (root.count > wanted)
            root.remove(wanted, root.count - wanted);
        while (root.count < wanted)
            root.append({ "place": root.count });
    }
}
