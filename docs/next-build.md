# Queued for the next build

Small changes Markus wants, but not worth a build of their own. Do them
together with the next build that is started for a better reason, then
delete the item here (and this file when it is empty).

- **SDDM: no automatic login as `plasma-setup`** (VM log, 2026-12-10). Fedora 45
  ships KDE's first-run assistant plasma-setup, which leaves an SDDM setting
  that tries to log in automatically as user `plasma-setup` (who doesn't
  exist): `could not obtain user info (plasma-setup)` … `Autologin failed!` at
  every boot. Harmless (the normal greeter appears), but costs a moment. Fix in
  55-login.sh: find the config (`grep -rl plasma-setup /usr/lib/sddm/sddm.conf.d
  /etc/sddm.conf.d`), and switch it off in our own SDDM config
  (`[Autologin]` with empty `User=`/`Session=`), plus a build check that no
  SDDM config still names plasma-setup. Keep the plasma-setup package itself
  for the ISO (see lessons-learned §7).
  **Boot test 2026-12-11 found the source:** `plasma-setup.service` is
  *enabled* in the image (plasma-setup 6.8.4) and logs in as user
  `plasma-setup` (created by sysusers) when SDDM starts; `/etc/sddm.conf`
  itself has no `User=`. On a fresh machine without users this is KDE's
  first-user assistant (wanted for the ISO); on installed systems it only
  fails. Fix: `systemctl disable plasma-setup.service` in 55-login.sh (the ISO
  build enables it again for the first boot), check in the build.
- **gladsheim-flathub out of the boot** (boot test 2026-12-11): it is a
  oneshot `WantedBy=multi-user.target`, so whenever it has work (first boot,
  changed Flatpak list, a failed earlier run) the boot isn't "finished" until
  ~1 GB of runtimes and apps are downloaded (TimeoutStartSec=30min). Start it
  from a timer instead (e.g. `OnBootSec=2min`, `OnUnitInactiveSec=6h` until
  its stamp says done), like Starhaven's flatpak setup.
