# Notices

## Repline is a modified version of openGym

Repline is built from [openGym](https://github.com/DuarteSantos8/openGym), © Duarte Santos and contributors, licensed
under the GNU Affero General Public License, version 3 (see [LICENSE](LICENSE)). The exact upstream commit is recorded
in [upstream.env](upstream.env).

Repline was first published in December 2026. What it changes, in the terms of section 5 of the licence:

- new features: Lift lines and lift goals, the animated muscle figure, the two-frame drawings of the movements, the
  iPhone Duo and iPad layouts and the tabletop mode, the one-time purchase (Repline Pass), the first screen, the visual theme and motion;
- a different name, icon, colours, bundle identifiers, app group and URL scheme;
- removed: the bundled exercise media (see below), the donation links, the alternate app icons, the Garmin link,
  NFC stickers, universal links to opengym.ch, the Background Assets animation packs; the seasonal decorations are
  off by default.

Every change is in this folder: `app/` holds Repline's own files and `assemble/apply.mjs` lists each edit made to an
upstream file. `assemble/prepare.sh` rebuilds the app from the pinned upstream commit and this folder. Together with
the upstream repository this is the complete corresponding source of the app distributed as Repline. Repline as a
whole is offered under the same licence, AGPL-3.0, including upstream's additional permission for app-store
distribution where it applies.

Repline is not affiliated with, sponsored by or endorsed by the openGym project or its author. "openGym" is named
only to say what Repline is built on.

Upstream's own third-party notices (its `NOTICE.md` and dependency licences) continue to apply to the parts of
Repline that come from openGym.

## Exercise media

openGym's exercise stills and animations are © Aliaksandr Makatserchyk, Gym visual (gymvisual.com), and are licensed
for use in openGym only. **Repline does not include them.** The default build removes every reference to them and
draws its own animated muscle figure from the body outlines openGym uses (derived from MuscleMap by Melih Colpan,
MIT License, reproduced in upstream's `NOTICE.md`) and openGym's own muscle data. A build made with
`REPLINE_MEDIA=1` includes that media and may only be distributed by someone who holds their own licence from Gym
visual covering it.

## Exercise drawings

The drawings of the movements (`app/public/moves`, two per exercise: its start and its end) come from
[Everkinetic](https://github.com/everkinetic/data), an open data project based on everkinetic.com, created by Greg
Priday, and are licensed under the Creative Commons Attribution-ShareAlike 4.0 International licence
(https://creativecommons.org/licenses/by-sa/4.0/). They were changed as follows by `tools/moves.py`: the white
backdrop was removed, the numbers were rounded, and the few drawings the project only publishes as bitmaps were
traced back into lines. The files in `app/public/moves` are offered under the same licence, CC BY-SA 4.0, and anyone
may copy, change and reuse them on those terms, whatever the terms of the store the app was downloaded from. The app
credits them in Settings, About. No endorsement by Everkinetic or its author is implied.

## Outfit

The Outfit typeface (`app/public/fonts`) is © The Outfit Project Authors, licensed under the SIL Open Font License 1.1
(`app/public/fonts/OFL-Outfit.txt`).
