# Estilo Mac Media

MPRIS miniplayer with playback controls, a spectrum meter, and optional synchronized lyrics and cover art.

## Install

Requires Omarchy 4.6.1 or newer. Tested against Omarchy 4.6.1.

```sh
omarchy plugin add https://github.com/MarcianoDeHolanda/omarchy-estilo-mac-media.git --enable
```

## Usage

Start playback in Spotify or another MPRIS player, then open the media popup from the bar.

The spectrum meter reads the local audio output monitor only while the popup is open and playing. It requires Python, NumPy (`python-numpy` on Arch), and a local PulseAudio-compatible server, such as PipeWire with `pipewire-pulse`. Playback controls also work without the meter.

Select **Enable online lyrics and artwork** in the popup to enable online lookups until Quickshell restarts or you turn them off. While the popup is open, LRCLIB receives the track title, artist, album, and duration when available. Remote artwork uses allowlisted Spotify and YouTube image hosts. Local cover art also works while online lookups are off.

## Disable or remove

```sh
omarchy plugin disable notta.estilo-mac-media
# Or uninstall it
omarchy plugin remove notta.estilo-mac-media
```

[Estilo Mac theme](https://github.com/MarcianoDeHolanda/omarchy-estilo-mac-theme) · [MIT License](LICENSE)
