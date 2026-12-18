# Estilo Mac Media

MPRIS miniplayer with playback controls, a spectrum meter, and optional synchronized lyrics and cover art.

![Estilo Mac Media with its playback controls and synchronized lyrics](preview.png)

## Install

Compatible with Omarchy 4.5 and 4.6+. The widget has been tested in the Omarchy 4.6.1 shell.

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

## Preview credits

The preview uses a demo track and lyrics. The background is [Mountain peak emerging from soft clouds by Pascal Debrunner](https://unsplash.com/photos/mountain-peak-emerging-from-soft-clouds-at-dawn-3jacF_oRSQA), and the demo cover is a crop of [Snowy mountain peaks under a pink sky by Diego PH](https://unsplash.com/photos/snowy-mountain-peaks-under-pink-sky-VmRxRz0gD_s). The photographs are available under the [Unsplash License](https://unsplash.com/license).

The translucent popup is based on Omarchy's [PopupCard](https://github.com/omacom/omarchy/blob/quattro/shell/Ui/PopupCard.qml).
