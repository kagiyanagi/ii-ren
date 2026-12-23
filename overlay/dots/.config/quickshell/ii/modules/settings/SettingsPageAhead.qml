import QtQuick

/**
 * The settings page under a resting pointer, built hidden a few milliseconds per frame, so that the
 * click shows it instead of freezing the window while it is made. `take()` hands it over together
 * with the Loader that owns it; one that nobody takes makes room for the next.
 */
Item {
    id: ahead
    visible: false

    property Loader builder: null

    /// Empty: the pointer has left, or this page is not to be built before it is asked for.
    function aim(url) {
        dwell.url = url;
        if (url !== "" && url !== ahead.builder?.url)
            dwell.restart();
        else
            dwell.stop();
        if (ahead.builder)
            forgotten.restart();
    }

    /// Null when there is nothing ready to finish: the page is then loaded as ever.
    function take(url) {
        dwell.stop();
        const taken = ahead.builder;
        ahead.builder = null;
        if (taken && taken.url === url) {
            taken.asynchronous = false; // builds what is still missing, now
            if (taken.status === Loader.Ready)
                return taken;
        }
        ahead.letGo(taken);
        return null;
    }

    // Never while it is being built: a cancelled build has crashed the shell before.
    function letGo(loader) {
        if (loader?.status === Loader.Loading)
            loader.statusChanged.connect(() => loader.destroy());
        else
            loader?.destroy();
    }

    function drop() {
        ahead.take("");
    }

    Timer {
        id: dwell
        property string url: ""
        interval: 60 // a pointer on its way to another button is gone by then
        onTriggered: {
            if (ahead.builder?.status === Loader.Loading) {
                dwell.restart(); // one page at a time
                return;
            }
            ahead.drop();
            ahead.builder = builderComponent.createObject(ahead, { url: dwell.url });
            forgotten.restart();
        }
    }

    Timer {
        id: forgotten
        interval: 20000
        onTriggered: ahead.drop()
    }

    Component {
        id: builderComponent

        Loader {
            required property string url
            anchors.fill: parent
            asynchronous: true
            source: url
        }
    }
}
