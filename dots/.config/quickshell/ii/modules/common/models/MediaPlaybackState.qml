import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.modules.common
import qs.modules.common.functions
import qs.services
import "mediaPlayback.js" as Playback

/**
 * One player's playback as plain properties, for a widget that only has to draw it:
 * the player, its track, the cover art on disk, where in the track it is, the controls,
 * and on request a colour scheme taken from the art. MprisController still decides
 * which player is active; `pinnedPlayer` overrides it for this one widget and lets go
 * when that player leaves the bus. A widget that shows the position sets `ticking`:
 * MPRIS only sends a position on a seek, so it is asked for while something plays.
 */
NestableObject {
    id: root

    property MprisPlayer pinnedPlayer: null
    readonly property list<MprisPlayer> players: MprisController.players
    readonly property MprisPlayer player: root.pinnedPlayer ?? MprisController.activePlayer
    readonly property bool hasPlayer: root.player !== null

    readonly property bool isPlaying: root.player?.isPlaying ?? false
    readonly property bool canSeek: root.player?.canSeek ?? false
    readonly property bool canGoNext: root.player?.canGoNext ?? false
    readonly property bool canGoPrevious: root.player?.canGoPrevious ?? false

    // As the player sends them, "" when it sends nothing: each widget words its own fallback.
    readonly property string title: root.player?.trackTitle ?? ""
    readonly property string artist: root.player?.trackArtist ?? ""
    readonly property string album: root.player?.trackAlbum ?? ""
    readonly property bool hasTrack: root.title.length > 0

    readonly property string artUrl: MprisController.artUrlFor(root.player)
    // A local file once CoverArt has it, "" until then.
    readonly property string artSource: CoverArt.source(root.artUrl)

    readonly property real position: root.player?.position ?? 0
    readonly property real length: root.player?.length ?? 0
    readonly property real elapsed: Playback.elapsed(root.position, root.length)
    readonly property real progress: Playback.progress(root.position, root.length)

    property bool ticking: false
    property int tickInterval: 1000

    // Off by default: quantising the art reads the whole image on every track.
    property bool albumColors: false
    property int albumColorDepth: 0
    readonly property color artColor: quantizer.colors[0] ?? Appearance.colors.colPrimary
    readonly property color albumColor: ColorUtils.mix(root.artColor, Appearance.colors.colPrimaryContainer, 0.8) || Appearance.m3colors.m3secondaryContainer
    property color schemeColor: root.albumColor
    readonly property AdaptedMaterialScheme albumScheme: AdaptedMaterialScheme {
        color: root.schemeColor
    }

    function togglePlaying(): void {
        root.player?.togglePlaying();
    }

    function play(): void {
        root.player?.play();
    }

    function pause(): void {
        root.player?.pause();
    }

    function next(): void {
        root.player?.next();
    }

    function previous(): void {
        root.player?.previous();
    }

    function seek(fraction: real): void {
        if (root.player)
            root.player.position = fraction * root.length;
    }

    function cyclePlayer(): void {
        root.pinnedPlayer = Playback.following(root.players, root.player);
    }

    Timer {
        running: root.ticking && root.isPlaying
        interval: root.tickInterval
        repeat: true
        onTriggered: root.player?.positionChanged()
    }

    ColorQuantizer {
        id: quantizer
        source: root.albumColors ? root.artSource : ""
        depth: root.albumColorDepth
        rescaleSize: 1
    }
}
