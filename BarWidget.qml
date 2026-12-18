import QtQuick
import QtQuick.Effects
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Lyrics.js" as Lyrics

BarWidget {
  id: root
  moduleName: "notta.estilo-mac-media"

  readonly property var players: Mpris.players.values.filter(p => p.canControl && p.trackTitle)
  readonly property var playing: players.find(p => p.isPlaying && !p.dbusName.includes("mpris-proxy"))
    ?? players.find(p => p.isPlaying) ?? null
  property var lastPlayer: null
  readonly property var player: playing ?? (players.includes(lastPlayer) ? lastPlayer : null)
  readonly property string title: player?.trackTitle ?? ""
  readonly property string artist: player?.trackArtist ?? ""
  readonly property string album: player?.trackAlbum ?? ""
  readonly property real duration: player?.lengthSupported ? Math.max(0, player.length) : 0
  readonly property bool canScrub: !!player?.canSeek && !!player?.positionSupported && duration > 0
  property real playbackPosition: 0
  readonly property string trackKey: JSON.stringify([player?.dbusName, player?.uniqueId, title, artist, album])
  property bool onlineMediaEnabled: false
  readonly property bool canLookup: onlineMediaEnabled && popupOpen && visible && !!title && !!artist
  readonly property bool canSync: !!player?.positionSupported && timedLines.length > 0
  readonly property var visibleLines: canSync
    ? Lyrics.visibleLines(timedLines, currentLine)
    : plainLines.slice(plainStart, plainStart + 3).map(text => ({text, active: false}))

  property bool popupOpen: false
  property var timedLines: []
  property var plainLines: []
  property int plainStart: 0
  property int currentLine: -1
  property string lyricsStatus: ""

  implicitWidth: player ? chip.implicitWidth : 0
  implicitHeight: barSize
  visible: !!player

  onPlayingChanged: if (playing) lastPlayer = playing
  Component.onCompleted: if (playing) lastPlayer = playing
  onTrackKeyChanged: {
    timedLines = []
    plainLines = []
    plainStart = 0
    currentLine = -1
    playbackPosition = 0
    syncPosition()
    lyricsStatus = ""
    if (canLookup) lookupDelay.restart()
  }
  onPopupOpenChanged: if (popupOpen) syncPosition()
  onCanLookupChanged: {
    if (canLookup) {
      if (lyricsStatus === "unavailable") lyricsStatus = ""
      lookupDelay.restart()
    } else {
      lookupDelay.stop()
    }
  }
  onOnlineMediaEnabledChanged: {
    if (onlineMediaEnabled) return
    timedLines = []
    plainLines = []
    plainStart = 0
    currentLine = -1
    lyricsStatus = ""
    request.running = false
  }
  onCanSyncChanged: syncPosition()
  onVisibleChanged: if (!visible) close()

  function close() { popupOpen = false }

  function syncPosition() {
    if (!popupOpen || !player?.positionSupported) return
    playbackPosition = Math.max(0, player.position)
    if (canSync) currentLine = Lyrics.activeLine(timedLines, playbackPosition)
  }

  function timeLabel(seconds) {
    const total = Math.max(0, Math.floor(seconds))
    return Math.floor(total / 60) + ":" + String(total % 60).padStart(2, "0")
  }

  function artworkUrl() {
    const url = player?.trackArtUrl ?? ""
    if (url.startsWith("file:///")) return url
    if (!onlineMediaEnabled) return ""

    // Remote artwork is optional and uses the media providers' image hosts.
    const spotifyId = /^spotify:image:([a-f0-9]+)$/i.exec(url)
    if (spotifyId) return "https://i.scdn.co/image/" + spotifyId[1]
    return /^https:\/\/(?:i\.scdn\.co|mosaic\.scdn\.co|image-cdn-ak\.spotifycdn\.com|i\.ytimg\.com|i9\.ytimg\.com)\//i.test(url)
      ? url : ""
  }

  Connections {
    target: root.popupOpen ? root.player : null
    function onPositionChanged() { root.syncPosition() }
  }

  Timer {
    interval: 120
    repeat: true
    running: root.popupOpen && !!root.player?.positionSupported && !!root.player?.isPlaying
    onRunningChanged: if (running) root.syncPosition()
    onTriggered: root.syncPosition()
  }

  Timer {
    id: lookupDelay
    interval: 180
    onTriggered: root.loadLyrics()
  }

  function changeVolume(direction) {
    if (!player) return
    if (player.volumeSupported && Number.isFinite(player.volume)) {
      player.volume = Math.max(0, Math.min(1, player.volume + direction * 0.05))
    } else {
      Util.execArgv(["omarchy-audio-output-volume", direction > 0 ? "raise" : "lower"])
    }
  }

  function loadLyrics() {
    if (!canLookup || request.running || lyricsStatus || plainLines.length || timedLines.length)
      return

    lyricsStatus = "loading"
    request.track = trackKey
    const query = [
      "--data-urlencode", "track_name=" + title.slice(0, 240),
      "--data-urlencode", "artist_name=" + artist.slice(0, 240)
    ]
    if (album) query.push("--data-urlencode", "album_name=" + album.slice(0, 240))
    if (player?.lengthSupported && player.length > 0 && player.length < 86400)
      query.push("--data-urlencode", "duration=" + Math.round(player.length))
    request.command = [
      "curl", "--disable", "--silent", "--show-error", "--get", "--proto", "=https",
      "--connect-timeout", "3", "--max-time", "8", "--max-filesize", "65536",
      "--user-agent", "EstiloMacOmarchy/1.0", "--url", "https://lrclib.net/api/get"
    ].concat(query)
    request.running = true
  }

  Process {
    id: request
    property string track: ""
    stdout: StdioCollector { id: response }
    onExited: function(code) {
      if (!root.onlineMediaEnabled) return
      if (track !== root.trackKey) {
        if (root.canLookup) lookupDelay.restart()
        return
      }

      root.lyricsStatus = "unavailable"
      if (code !== 0) return
      try {
        const result = JSON.parse(response.text)
        const timed = Lyrics.parseTimed(result.syncedLyrics)
        const plain = typeof result.plainLyrics === "string"
          ? result.plainLyrics.slice(0, 20000).split(/\r?\n/).map(text => text.trim()).filter(Boolean)
          : []
        root.timedLines = timed
        root.plainLines = plain.length ? plain : timed.filter(entry => entry.text).map(entry => entry.text)
        root.syncPosition()
        if (root.plainLines.length) root.lyricsStatus = ""
        else if (!result.statusCode || result.statusCode === 404) root.lyricsStatus = "missing"
      } catch (_) {}
    }
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  WidgetButton {
    id: chip
    anchors.fill: parent
    bar: root.bar
    text: root.player?.isPlaying ? "󰎆" : "󰏤"
    tooltipText: strings.t("media")
    onPressed: function(button) {
      if (button === Qt.LeftButton) root.popupOpen = !root.popupOpen
    }
  }

  MediaPopup {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(450))
    contentHeight: popup.fittedContentHeight(content.implicitHeight)

    Flickable {
      anchors.fill: parent
      clip: true
      contentWidth: width
      contentHeight: content.implicitHeight
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: content
        width: parent.width
        spacing: Style.space(8)

        Row {
          width: parent.width
          spacing: Style.space(12)

          Rectangle {
            id: cover
            width: Style.space(58)
            height: width
            radius: Style.space(10)
            color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.16)

            Text {
              anchors.centerIn: parent
              visible: artwork.status !== Image.Ready
              text: "󰎆"
              textFormat: Text.PlainText
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.iconLarge
            }

            SizedImage {
              id: artwork
              anchors.fill: parent
              url: root.popupOpen ? root.artworkUrl() : ""
              crop: true
              layer.enabled: status === Image.Ready
              layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: artworkMask
              }
            }

            Rectangle {
              id: artworkMask
              anchors.fill: parent
              radius: cover.radius
              visible: false
              layer.enabled: true
            }
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - cover.width - spectrum.width - parent.spacing * 2)
            spacing: Style.space(4)

            Text {
              width: parent.width
              text: root.title.slice(0, 240)
              textFormat: Text.PlainText
              wrapMode: Text.Wrap
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              width: parent.width
              visible: !!text
              text: root.artist.slice(0, 240)
              textFormat: Text.PlainText
              wrapMode: Text.Wrap
              color: Commons.Color.popups.text
              opacity: 0.75
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }
          }

          Spectrum {
            id: spectrum
            anchors.verticalCenter: parent.verticalCenter
            reacting: root.popupOpen && !!root.player?.isPlaying && !Style.reduceMotion
          }
        }
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: Style.space(4)
          LayoutMirroring.enabled: false
          LayoutMirroring.childrenInherit: true

          Control { iconText: "󰒮"; tooltipText: strings.t("previous"); enabled: !!root.player?.canGoPrevious; onClicked: root.player.previous() }
          Control {
            iconText: root.player?.isPlaying ? "󰏤" : "󰐊"
            tooltipText: strings.t(root.player?.isPlaying ? "pause" : "play")
            enabled: !!root.player?.canTogglePlaying
            onClicked: root.player.togglePlaying()
          }
          Control { iconText: "󰒭"; tooltipText: strings.t("next"); enabled: !!root.player?.canGoNext; onClicked: root.player.next() }
          Control { iconText: "󰝞"; tooltipText: strings.t("lower"); onClicked: root.changeVolume(-1) }
          Control { iconText: "󰝝"; tooltipText: strings.t("raise"); onClicked: root.changeVolume(1) }
        }

        Row {
          id: progressRow
          width: parent.width
          visible: root.duration > 0
          spacing: Style.space(6)
          LayoutMirroring.enabled: false
          LayoutMirroring.childrenInherit: true

          Timestamp {
            id: elapsed
            text: root.player?.positionSupported ? root.timeLabel(progress.liveValue) : "–:––"
          }

          PanelSlider {
            id: progress
            property string scrubTrack: root.trackKey

            width: Math.max(0, parent.width - elapsed.width - total.width - parent.spacing * 2)
            maximum: Math.max(1, root.duration)
            value: Math.min(root.playbackPosition, root.duration)
            enabled: root.canScrub
            step: 5
            knobSize: Style.space(8)
            trackHeight: Style.space(3)
            fillColor: Commons.Color.accent
            knobColor: Commons.Color.accent
            trackColor: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.24)
            Accessible.name: strings.t("position")

            onDraggingChanged: if (dragging) scrubTrack = root.trackKey
            onMoved: if (!dragging) scrubTrack = root.trackKey
            onReleased: function(position) {
              if (root.canScrub && scrubTrack === root.trackKey) {
                root.player.position = position
                root.syncPosition()
              }
              scrubTrack = root.trackKey
            }
          }

          Timestamp {
            id: total
            text: root.timeLabel(root.duration)
          }
        }

        PanelSeparator { width: parent.width }

        Text {
          width: parent.width
          visible: !root.onlineMediaEnabled
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: strings.t("onlineDetails")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Button {
          anchors.horizontalCenter: parent.horizontalCenter
          text: strings.t(root.onlineMediaEnabled ? "disableOnline" : "enableOnline")
          foreground: Commons.Color.popups.text
          onClicked: root.onlineMediaEnabled = !root.onlineMediaEnabled
        }

        Column {
          visible: root.onlineMediaEnabled
          width: parent.width
          spacing: Style.space(3)

          Repeater {
            model: 3

            delegate: Rectangle {
              id: lyricRow
              required property int index
              readonly property var line: root.visibleLines[index]
              readonly property bool highlighted: !!line?.active

              width: parent.width
              height: Math.max(Style.space(22), lyricText.implicitHeight + 2 * lyricRow.inset)
              radius: Style.space(6)
              visible: !!line || root.visibleLines.length > 0
              color: highlighted ? Qt.rgba(accent.r, accent.g, accent.b, 0.14) : "transparent"
              readonly property color accent: Commons.Color.accent
              readonly property int inset: Style.space(4)
              Behavior on color { ColorAnimation { duration: Style.duration(170) } }

              Text {
                id: lyricText
                width: Math.max(0, parent.width - Style.space(12))
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: lyricRow.line?.text ?? ""
                color: lyricRow.highlighted ? lyricRow.accent : Commons.Color.popups.text
                opacity: lyricRow.highlighted ? 1 : root.canSync ? 0.66 : 0.9
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                font.bold: lyricRow.highlighted
                onTextChanged: if (lyricRow.highlighted && !Style.reduceMotion) emphasis.restart()

                NumberAnimation {
                  id: emphasis
                  target: lyricText
                  property: "scale"
                  from: 0.97
                  to: 1
                  duration: Style.duration(180)
                  easing.type: Easing.Bezier
                  easing.bezierCurve: Style.easeOut
                }
              }
            }
          }

          Text {
            width: parent.width
            visible: root.visibleLines.length === 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: strings.t(root.lyricsStatus || (root.artist ? "loading" : "missing"))
            color: Commons.Color.popups.text
            opacity: 0.75
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Button {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.lyricsStatus === "unavailable"
            text: strings.t("retry")
            foreground: Commons.Color.popups.text
            onClicked: {
              root.lyricsStatus = ""
              root.loadLyrics()
            }
          }

          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !root.canSync && root.plainLines.length > 0
            spacing: Style.space(4)

            Control {
              visible: root.plainLines.length > 3
              iconText: "󰅃"
              tooltipText: strings.t("previousLines")
              enabled: root.plainStart > 0
              onClicked: root.plainStart = Math.max(0, root.plainStart - 3)
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: strings.t("unsynced")
              textFormat: Text.PlainText
              color: Commons.Color.popups.text
              opacity: 0.65
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            Control {
              visible: root.plainLines.length > 3
              iconText: "󰅀"
              tooltipText: strings.t("nextLines")
              enabled: root.plainStart + 3 < root.plainLines.length
              onClicked: root.plainStart += 3
            }
          }
        }
      }
    }
  }

  component Timestamp: Text {
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    opacity: 0.7
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component Control: Button {
    Accessible.name: tooltipText
    foreground: Commons.Color.popups.text
    horizontalPadding: Style.space(6)
    verticalPadding: Style.space(5)
    opacity: enabled ? 1 : 0.35
  }
}
