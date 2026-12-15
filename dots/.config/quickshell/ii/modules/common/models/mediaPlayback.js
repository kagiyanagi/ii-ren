// Playback maths behind MediaPlaybackState.qml, which every desktop media widget
// reads its progress from. mediaPlayback.test.js checks it with `node`.

// 0..1 through the track. A length of 0 is a stream or a player that will not say,
// and a position past the end is a player that has not caught up with its new track.
function progress(position, length) {
    if (!(length > 0) || !(position > 0))
        return 0;
    return Math.min(1, position / length);
}

// The time the readout shows: never past the length it is shown against.
function elapsed(position, length) {
    return Math.min(position, length);
}

// The player after `current`, wrapping; the first one when `current` is not listed.
function following(players, current) {
    if (!players || players.length === 0)
        return null;
    return players[(players.indexOf(current) + 1) % players.length];
}

if (typeof module !== "undefined")
    module.exports = { progress, elapsed, following };
