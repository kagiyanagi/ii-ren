import QtQuick
import qs
import qs.modules.common

/**
 * A file held over the sidebar's button opens the sidebar, to be dropped in there. Picking the
 * file up was a click outside, which had closed it. Audio and video lead to the Transcribe tab;
 * anything else, or a file whose name is not known yet, to the tab that was open last.
 */
DropArea {
    id: root

    property string screenName: ""
    property string tab: ""

    anchors.fill: parent
    keys: ["text/uri-list"]

    function look(drag: var): void {
        const media = /\.(mp3|m4a|m4b|aac|ogg|oga|opus|flac|wav|wma|amr|aiff?|mp4|m4v|mkv|webm|mov|avi|mpe?g|3gp|ts|wmv|flv)$/i;
        root.tab = Config.options.policies.transcribe !== 0 && drag.urls.some(url => media.test(url.toString())) ? "mic" : "";
    }

    onEntered: drag => {
        root.look(drag);
        dwell.restart();
    }
    onPositionChanged: drag => {
        if (root.tab.length === 0)
            root.look(drag);
    }
    onExited: dwell.stop()

    // Long enough that passing over the bar opens nothing. Never disabled instead: with a drag
    // inside, it would miss the leaving and take no other.
    Timer {
        id: dwell
        interval: 300
        onTriggered: {
            if (GlobalStates.sidebarLeftOpen)
                return;
            if (root.tab.length > 0)
                GlobalStates.policiesRequestTabIcon = root.tab;
            GlobalStates.openLeftSidebar(root.screenName);
        }
    }
}
