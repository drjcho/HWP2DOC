# Fonts

The bundled font files and their license texts.

## What is bundled

Two families from the official Nanum project page of Naver, in the regular and
the bold weight:

| File | Family | Weight |
|---|---|---|
| `NanumGothic.ttf` | NanumGothic | regular |
| `NanumGothicBold.ttf` | NanumGothic | bold |
| `NanumMyeongjo.ttf` | NanumMyeongjo | regular |
| `NanumMyeongjoBold.ttf` | NanumMyeongjo | bold |

The license text of each family is the file next to it:
`NanumGothic-OFL.txt` and `NanumMyeongjo-OFL.txt`. Both are the SIL Open Font
License 1.1, as the Nanum project states it. The checksums and the source URLs
are in `NOTICE.md` in the project root.

The four files are 17,357,120 bytes together.

## What is not bundled

The Hancom fonts (함초롬바탕, 함초롬돋움) are not part of this software and are
never downloaded by it. They are used only when the user has already installed
them on the same Mac.

## How the files are used

Nothing in the repository installs these files into `~/Library/Fonts` and nothing
changes the default applications or the file associations of the Mac. The
command line tool registers them for its own process with `--fontdir`:

    swift run hwpxconv --fontdir Fonts document.hwpx

The application registers them the same way, in its own process. A font the user
has installed on the Mac takes precedence over a bundled font of the same name.
