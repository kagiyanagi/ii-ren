pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.services
import QtQuick
import Quickshell

/**
 * The formulas of the agent's replies, on LatexRenderer: a few at a time, each asked for once,
 * and measured, so the text can hold a formula's place. A reply can hold hundreds, and is
 * looked through again with every piece that arrives.
 */
Singleton {
    id: root

    /** expression → { path, width, height }, or null for one that could not be drawn. */
    property var drawn: ({})
    /** A blank image. Sized by its tag, it holds a formula's place in rich text. */
    readonly property string placeholder: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGBgAAAABQABpfZFQAAAAABJRU5ErkJggg=="

    readonly property int atOnce: 4
    property var _asked: ({})
    property var _waiting: []
    property var _running: ({}) // hash → expression

    signal ready(string expression)

    function get(expression: string): var {
        return root.drawn[expression] ?? null;
    }

    function request(expression: string): void {
        if (root._asked[expression])
            return;
        root._asked[expression] = true;
        root._waiting.push(expression);
        root._next();
    }

    /** The transcript that showed them is gone. A formula asked for again is drawn again. */
    function forget(): void {
        root.drawn = ({});
        root._asked = ({});
        root._waiting = [];
    }

    function _next(): void {
        while (Object.keys(root._running).length < root.atOnce && root._waiting.length > 0) {
            const expression = root._waiting.shift();
            // One drawn before answers inside the call, before its hash is known here.
            root._starting = expression;
            const hash = LatexRenderer.requestRender(expression, { padding: 4 })[0];
            if (root._starting === expression && hash.length > 0)
                root._running[hash] = expression;
            root._starting = "";
        }
    }
    property string _starting: ""

    function _done(hash: string, path: string): void {
        const expression = root._running[hash] ?? root._starting;
        if (expression.length === 0)
            return; // somebody else's
        delete root._running[hash];
        if (root._starting === expression)
            root._starting = "";
        if (path.length > 0 && root._asked[expression]) {
            // A local image loads at once, so it knows its size as soon as it is made.
            const probe = sizeProbe.createObject(probeHost, { source: `file://${path}` });
            root.drawn[expression] = { path: path, width: probe.implicitWidth, height: probe.implicitHeight };
            probe.destroy();
        } else if (root._asked[expression]) {
            root.drawn[expression] = null;
        }
        if (root._asked[expression])
            root.ready(expression);
        Qt.callLater(root._next);
    }

    Connections {
        target: LatexRenderer
        function onRenderFinished(hash: string, imagePath: string): void {
            root._done(hash, imagePath);
        }
        function onRenderFailed(hash: string, error: string): void {
            root._done(hash, "");
        }
    }

    Item {
        id: probeHost
        visible: false
    }
    Component {
        id: sizeProbe
        Image {
            cache: false
        }
    }
}
