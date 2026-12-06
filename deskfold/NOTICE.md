# Deskfold — origin and licences

Deskfold is built from **Duo Desktop** by Ben Thompson, https://github.com/Stratechery/duo-desktop, released under
the MIT Licence (`LICENSE`, kept as it came). The commit it was taken from is in `UPSTREAM`.

## What was taken

- `app/`: the iPhone app, its tests, its build scripts and its notices, as they were at that commit.
- `patches/`: Duo Desktop's changes to Glass Act, unchanged. Glass Act itself is not copied here: the build fetches it
  at the commit in `app/GLASSACT_COMMIT` and applies the patches (`app/scripts/fetch-glassact.sh`).
- `host/`: the two scripts that build the Mac's Host from Glass Act and the patches, unchanged.
- `jetkvm-client/`: Duo Desktop's own JetKVM client, unchanged. It is only linked by a build made with `DUO_JETKVM=YES`,
  which this repository does not make yet.
- `THIRD-PARTY.md`: Duo Desktop's own `NOTICE.md`, unchanged, with every third-party licence.

## What was left out, and why

| Left out | Reason |
|---|---|
| The name "Duo Desktop" | Another company already sells a product under that name |
| Duo Desktop's icon (`icon/`) | It carries its author's own mark |
| `royalvnc/` (Basic Screen Sharing) | Duo Desktop says it is not finished; a build with `DUO_VNC=YES` is not possible here |
| `docs/` and the README | They describe building Duo Desktop for oneself, with its pictures |

## What was changed

- The name written out in the app's texts, tests and notices: "Duo Desktop" became "Deskfold".
- The identifier: `com.example.duodesktop` became `com.padelup.deskfold` (`app/project.yml` and the labels in the code).
- `app/Notices/DuoDesktopNotice.txt`, shown under About: it now starts with Duo Desktop's own credit and licence.
- The icon: `tools/make_icon.py` draws it.

## What is built

`.github/workflows/deskfold-build.yml` and `deskfold-testflight.yml` make the project with
`DUO_TERMINAL=YES DUO_RDP=YES`: Screen Sharing (a Mac running the Host), Remote Desktop (a Windows PC) and Terminal
(SSH). FreeRDP 3.33.1 and OpenSSL 3.6.5 are built from their pinned sources by `app/scripts/build-freerdp.sh`.

## Credits

Everything Duo Desktop builds on is listed in `THIRD-PARTY.md` and shown in the app under About: Glass Act (MIT,
Brian Lopez) with libwebp and libaom, SwiftTerm (MIT), swift-nio-ssh and its packages (Apache-2.0), FreeRDP and
OpenSSL (Apache-2.0).

Mac, macOS, iPhone and iPhone Duo are trademarks of Apple Inc. Windows and Remote Desktop are trademarks of Microsoft
Corporation. Deskfold isn't affiliated with or endorsed by Apple or Microsoft, nor by the authors of Duo Desktop or
Glass Act.
