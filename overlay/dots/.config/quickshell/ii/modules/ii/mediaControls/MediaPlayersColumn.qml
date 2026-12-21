pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.media
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import "../bar/widgets/media"

// The media popup's content: a card per player in the bar's chosen popup style,
// or a placeholder. Shared by the bar's popup (MediaControls) and the dock's.
ColumnLayout {
    id: root

    property list<real> visualizerPoints: []
    property int placeholderAlignment: Qt.AlignHCenter
    readonly property var meaningfulPlayers: filterDuplicatePlayers(MprisController.players)
    readonly property real widgetWidth: Appearance.sizes.mediaControlsWidth
    readonly property real widgetHeight: Appearance.sizes.mediaControlsHeight
    property real popupRounding: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1

    function filterDuplicatePlayers(players) {
        let filtered = [];
        let used = new Set();

        for (let i = 0; i < players.length; ++i) {
            if (used.has(i))
                continue;
            let p1 = players[i];
            let group = [i];

            // Find duplicates by trackTitle prefix
            for (let j = i + 1; j < players.length; ++j) {
                let p2 = players[j];
                if (p1.trackTitle && p2.trackTitle && (p1.trackTitle.includes(p2.trackTitle) || p2.trackTitle.includes(p1.trackTitle)) || (Math.abs(p1.position - p2.position) <= 2 && Math.abs(p1.length - p2.length) <= 2)) {
                    group.push(j);
                }
            }

            // Pick the one with non-empty trackArtUrl, or fallback to the first
            let chosenIdx = group.find(idx => players[idx].trackArtUrl && players[idx].trackArtUrl.length > 0);
            if (chosenIdx === undefined)
                chosenIdx = group[0];

            filtered.push(players[chosenIdx]);
            group.forEach(idx => used.add(idx));
        }
        return filtered;
    }

    // Positive gap: each card carries its own shadow (StyledRectangularShadow
    // bleeding past the card bounds), and a negative spacing here made the
    // card surfaces themselves overlap when two or more players are open.
    spacing: Appearance.sizes.elevationMargin

    Repeater {
        model: ScriptModel {
            values: root.meaningfulPlayers
        }
        delegate: Loader {
            id: delegateLoader
            required property MprisPlayer modelData

            sourceComponent: {
                switch (Config.options.bar.mediaPlayer.popupStyle) {
                case "expressive": return expressiveComp;
                case "android": return androidComp;
                default: return standardComp;
                }
            }

            Component {
                id: expressiveComp
                ExpressiveMediaCard {
                    player: delegateLoader.modelData
                }
            }

            Component {
                id: androidComp
                AndroidMediaPopup {
                    player: delegateLoader.modelData
                    visualizerPoints: root.visualizerPoints
                    implicitWidth: root.widgetWidth
                    implicitHeight: root.widgetHeight
                }
            }

            Component {
                id: standardComp
                PlayerControl {
                    player: delegateLoader.modelData
                    visualizerPoints: root.visualizerPoints
                    implicitWidth: root.widgetWidth
                    implicitHeight: root.widgetHeight
                    radius: root.popupRounding
                }
            }
        }
    }

    Item {
        // No player placeholder
        Layout.alignment: root.placeholderAlignment
        Layout.leftMargin: Appearance.sizes.hyprlandGapsOut
        Layout.rightMargin: Appearance.sizes.hyprlandGapsOut
        visible: root.meaningfulPlayers.length === 0
        implicitWidth: placeholderBackground.implicitWidth + Appearance.sizes.elevationMargin
        implicitHeight: placeholderBackground.implicitHeight + Appearance.sizes.elevationMargin

        StyledRectangularShadow {
            target: placeholderBackground
        }

        Rectangle {
            id: placeholderBackground
            anchors.centerIn: parent
            color: Appearance.colors.colLayer0
            radius: root.popupRounding
            property real padding: 20
            implicitWidth: placeholderLayout.implicitWidth + padding * 2
            implicitHeight: placeholderLayout.implicitHeight + padding * 2

            ColumnLayout {
                id: placeholderLayout
                anchors.centerIn: parent

                StyledText {
                    text: Translation.tr("No active player")
                    font.pixelSize: Appearance.font.pixelSize.large
                }
                StyledText {
                    color: Appearance.colors.colSubtext
                    text: Translation.tr("Make sure your player has MPRIS support\nor try turning off duplicate player filtering")
                    font.pixelSize: Appearance.font.pixelSize.small
                }
            }
        }
    }
}
