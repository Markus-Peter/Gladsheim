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
