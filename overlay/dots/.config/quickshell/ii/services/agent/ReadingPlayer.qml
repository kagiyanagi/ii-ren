import qs.modules.common
import QtQuick
import QtMultimedia

/**
 * Read-aloud's player: one part's clip at a time, moved about the reading by
 * ReadAloud, which builds it only when something is read (a MediaPlayer starts
 * QtMultimedia's audio thread). It never cuts a clip off: the volume fades to zero
 * first, then MediaPlayer.stop() drains the stream as a clip ending on its own
 * does, since a cut mid-waveform into a Bluetooth A2DP sink is a loud buzz.
 * tools/check-reading-player.py drives it in a real MediaPlayer.
 */
Item {
    id: reader

    /** Each part's clip, {path, marks, duration}, by part index. */
    property var clips: []
    property alias muted: readerOutput.muted
    readonly property alias player: readerPlayer
    readonly property alias markClock: readerMarks
    /** Which part's clip is in the player, or -1. */
    property int loadedIndex: -1
    // Where to put the clip once it has loaded, whether to play it then,
    // and whether from silence: a clip entered mid-sentence fades in.
    property real startAt: 0
    property bool playOnLoad: false
    property bool fadeIn: false
    // The clip being loaded. A seek before the load is dropped, so it waits for
    // LoadedMedia -- after LoadingMedia, because a source changed mid-play first
    // reports the old clip loaded (both measured, Qt 6.12).
    property bool loading: false

    /** The clip of part `index` played to its end. */
    signal partEnded(int index)

    MediaDevices {
        id: readerDevices
    }

    MarkClock {
        id: readerMarks
        player: readerPlayer
        marks: reader.loadedIndex >= 0 ? (reader.clips[reader.loadedIndex]?.marks ?? []) : []
    }

    MediaPlayer {
        id: readerPlayer
        audioOutput: AudioOutput {
            id: readerOutput
            device: readerDevices.defaultAudioOutput
            volume: 1
        }

        onMediaStatusChanged: {
            const status = readerPlayer.mediaStatus;
            if (status === MediaPlayer.LoadingMedia) {
                reader.loading = true;
            } else if (status === MediaPlayer.LoadedMedia && reader.loading) {
                reader.loading = false;
                readerPlayer.position = reader.startAt;
                readerMarks.jump(reader.startAt);
                if (!reader.playOnLoad) {
                    readerPlayer.pause();
                    return;
                }
                readerPlayer.play();
                if (reader.fadeIn)
                    resumeFade.start();
            } else if (status === MediaPlayer.EndOfMedia) {
                reader.partEnded(reader.loadedIndex);
            }
        }

        onErrorOccurred: (error, message) => {
            console.log("[Agent/tts] playback error:", message);
            reader.partEnded(reader.loadedIndex);
        }
    }

    /** Put part `index`'s clip in the player at `startMs`, playing or held there. */
    function load(index: int, path: string, startMs: real, play: bool): void {
        fadeOut.stop();
        pauseFade.stop();
        resumeFade.stop();
        reader.loadedIndex = index;
        reader.startAt = startMs;
        reader.playOnLoad = play;
        reader.fadeIn = startMs > 0;
        reader.loading = false;
        readerPlayer.stop();
        readerPlayer.source = "";
        readerOutput.volume = reader.fadeIn ? 0 : 1;
        readerPlayer.source = `file://${path}`;
    }

    /** Move within the clip in the player -- back as well as on. */
    function seekWithin(ms: real, play: bool): void {
        // A clip fading out to be let go is wanted again: left running, the fade
        // let it go under the move back, and the reading sat silent.
        fadeOut.stop();
        if (reader.loading) {
            reader.startAt = ms;
            reader.playOnLoad = play;
            return;
        }
        readerPlayer.position = ms;
        readerMarks.jump(ms);
        if (play)
            reader.release();
        else
            reader.hold();
    }

    /** Fade to silence, then hold where it is. */
    function hold(): void {
        resumeFade.stop();
        if (reader.loading)
            reader.playOnLoad = false;
        else if (readerPlayer.playbackState === MediaPlayer.PlayingState)
            pauseFade.start();
    }

    /** Go on from where it was held, fading back in. */
    function release(): void {
        pauseFade.stop();
        if (reader.loading) {
            reader.playOnLoad = true;
            return;
        }
        if (readerPlayer.playbackState !== MediaPlayer.PlayingState) {
            readerOutput.volume = 0;
            readerPlayer.play();
        }
        resumeFade.start();
    }

    /** Fade to silence, then let the clip go. */
    function fadeAndStop(): void {
        pauseFade.stop();
        resumeFade.stop();
        if (readerPlayer.playbackState !== MediaPlayer.PlayingState) {
            reader.unload();
            return;
        }
        if (!fadeOut.running)
            fadeOut.start();
    }

    /** Nothing in the player any more. */
    function unload(): void {
        fadeOut.stop();
        pauseFade.stop();
        resumeFade.stop();
        reader.loadedIndex = -1;
        reader.loading = false;
        readerPlayer.stop();
        readerPlayer.source = "";
        readerOutput.volume = 1;
    }

    // Fade first, on an effects spec (volume must never overshoot), then stop:
    // the stream drains with silence in it rather than being cut mid-waveform.
    SequentialAnimation {
        id: fadeOut
        NumberAnimation {
            target: readerOutput
            property: "volume"
            to: 0
            duration: Appearance.animation.elementMoveFast.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
        }
        ScriptAction {
            script: reader.unload()
        }
    }

    // A pause is the same exit as a stop, on the fast-exit spec; going on is its
    // enter, the volume back up on the default effects spec.
    SequentialAnimation {
        id: pauseFade
        NumberAnimation {
            target: readerOutput
            property: "volume"
            to: 0
            duration: Appearance.animation.elementMoveExit.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animation.elementMoveExit.bezierCurve
        }
        ScriptAction {
            script: readerPlayer.pause()
        }
    }
    NumberAnimation {
        id: resumeFade
        target: readerOutput
        property: "volume"
        to: 1
        duration: Appearance.animation.elementMoveFast.duration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
    }
}
