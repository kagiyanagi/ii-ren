pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * What is going on, over the message box: the agent's own words for what it is at, or
 * a reply being read out, as Android's media seek bar. Up for the whole of a turn, as a gap in
 * it would read as the agent having stopped.
 */
AgentFold {
    id: root

    /** A reading owns the line. */
    readonly property bool reading: AgentService.speakingMessageId.length > 0
    readonly property bool working: AgentService.busy && !AgentService.pendingApproval && !AgentService.pendingClarify
    /** A paused reading is all there is: nothing is working. */
    readonly property bool still: AgentService.speakingPaused && !AgentService.busy && AgentService.setupText.length === 0

    readonly property string words: AgentService.setupText.length > 0 ? AgentService.setupText
        : AgentService.statusText.length > 0 ? AgentService.statusText : Translation.tr("Working on it")

    shown: root.reading
        || (Config.options.agent.showStatusLine && (root.working || AgentService.setupText.length > 0))

    // The line empties as it leaves; what it said goes with it.
    property string lastWords: ""
    onWordsChanged: if (root.shown) root.lastWords = root.words
    onShownChanged: if (root.shown) root.lastWords = root.words

    RowLayout {
        width: root.width
        height: 32
        spacing: ClockStyle.gapSmall

        MaterialLoadingIndicator {
            Layout.leftMargin: ClockStyle.gapTiny
            // A circle in its circle while a paused reading is all that is going on.
            implicitSize: 24
            loading: root.shown && !root.still
        }

        StyledText {
            visible: !root.reading
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            font.pixelSize: ClockStyle.textSmall + 1
            color: ClockStyle.colOnSurfaceVariant
            text: root.shown ? root.words : root.lastWords
        }

        // Wavy while it is heard, flat while it is not. Dragged, the transcript marks the word
        // it is at as it goes; let go, the reading goes on from that word.
        StyledSlider {
            id: bar
            visible: root.reading
            Layout.fillWidth: true
            Layout.fillHeight: true
            configuration: StyledSlider.Configuration.Wavy
            // Nothing to place it against until the first part is made.
            enabled: AgentService.readingDuration > 0
            waveAmplitudeMultiplier: AgentService.readingPlaying ? 0.5 : 0
            animateWave: AgentService.readingPlaying && bar.visible
            // The arrow keys move five seconds, as a video player's do.
            stepSize: AgentService.readingDuration > 0 ? Math.min(1, 5000 / AgentService.readingDuration) : 0
            usePercentTooltip: false
            tooltipContent: `${StringUtils.friendlyTimeForSeconds(bar.value * AgentService.readingDuration / 1000)} / ${StringUtils.friendlyTimeForSeconds(AgentService.readingDuration / 1000)}`

            // Bumped every frame the reading plays: the position comes off the wall clock,
            // which no binding can see change, and the player reports ten times a second.
            property int frame: 0
            FrameAnimation {
                running: AgentService.readingPlaying && bar.visible && !bar.pressed && AgentService.viewingAgent
                onTriggered: bar.frame++
            }
            Binding {
                target: bar
                property: "value"
                when: !bar.pressed
                restoreMode: Binding.RestoreNone
                value: bar.frame >= 0 && AgentService.readingDuration > 0
                    ? Math.min(1, AgentService.readingPositionNow() / AgentService.readingDuration) : 0
            }

            onPressedChanged: {
                const ms = bar.value * AgentService.readingDuration;
                if (bar.pressed)
                    AgentService.beginScrub(ms);
                else
                    AgentService.endScrub(ms);
            }
            onMoved: {
                const ms = bar.value * AgentService.readingDuration;
                if (bar.pressed)
                    AgentService.scrubTo(ms);
                else
                    AgentService.seekReading(ms);
            }
        }

        AgentActionButton {
            visible: root.reading
            glyph: AgentService.speakingPaused ? "play_arrow" : "pause"
            tip: AgentService.speakingPaused ? Translation.tr("Go on reading") : Translation.tr("Pause reading")
            onClicked: AgentService.speakingPaused ? AgentService.resumeSpeaking() : AgentService.pauseSpeaking()
        }
        AgentActionButton {
            visible: root.reading
            glyph: "close"
            tip: Translation.tr("Stop reading (Esc)")
            onClicked: AgentService.stopSpeaking()
        }
    }
}
