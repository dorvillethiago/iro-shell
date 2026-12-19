pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// What is playing, apart from how it is shown: the player that counts (one playing, else one
// paused, else the first), its track and what it can do. MediaPlayer.qml and any layout's own
// media view read this. trackChanged fires when a playing player starts another track.
Singleton {
    id: media

    // Bumped whenever any player changes, so the bindings below are read again
    property int epoch: 0

    Instantiator {
        model: Mpris.players
        delegate: Connections {
            required property var modelData
            target: modelData
            function onPlaybackStateChanged() { media.epoch++; }
            function onIsPlayingChanged() { media.epoch++; }
            function onTrackArtUrlChanged() { media.epoch++; }
            function onTrackTitleChanged() { media.epoch++; }
            function onTrackArtistChanged() { media.epoch++; }
            function onCanGoPreviousChanged() { media.epoch++; }
            function onCanGoNextChanged() { media.epoch++; }
            // browsers name a new track before its length: read it again when it comes
            function onLengthChanged() { media.epoch++; }
            function onLengthSupportedChanged() { media.epoch++; }
            function onPositionSupportedChanged() { media.epoch++; }
        }
    }

    readonly property var player: {
        void epoch;
        const players = Mpris.players ? Mpris.players.values : null;
        if (!players || players.length === 0) return null;
        for (const p of players)
            if (p && p.isPlaying) return p;
        for (const p of players)
            if (p && p.playbackState === MprisPlaybackState.Paused) return p;
        return players[0];
    }

    readonly property bool hasMedia: player !== null
    readonly property bool isPlaying: { void epoch; return player?.isPlaying ?? false; }
    readonly property string artUrl: { void epoch; return player?.trackArtUrl ?? ""; }
    readonly property string title: { void epoch; return player?.trackTitle ?? ""; }
    readonly property string artist: { void epoch; return player?.trackArtist ?? ""; }
    readonly property bool canPrevious: { void epoch; return player?.canGoPrevious ?? true; }
    readonly property bool canNext: { void epoch; return player?.canGoNext ?? true; }
    // Seconds; the position is read when asked (players don't signal it while playing)
    // 0 when the player doesn't tell its time (Firefox, for one: no length, the position always
    // 0); a bar or a time from that would be made up
    readonly property real length: { void epoch; return MediaState.timed(player) ? player.length : 0; }
    function timed(p: var): bool {
        return (p?.lengthSupported ?? false) && (p?.positionSupported ?? false) && (p?.length ?? 0) > 0;
    }
    function position(): real {
        return player?.position ?? 0;
    }

    // A new track while playing (not the same one again, not a pause)
    signal trackChanged()
    property string lastTrack: ""
    readonly property string trackKey: isPlaying ? title + "\u0001" + artist : lastTrack
    onTrackKeyChanged: {
        if (trackKey !== lastTrack && title !== "") {
            lastTrack = trackKey;
            trackChanged();
        }
    }

    function previous(): void {
        if (player && canPrevious) player.previous();
    }
    function next(): void {
        if (player && canNext) player.next();
    }
    function togglePlaying(): void {
        if (player) player.togglePlaying();
    }
}
