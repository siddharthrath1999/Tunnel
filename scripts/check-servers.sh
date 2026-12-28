#!/bin/bash
# Checks films on an SFTP server (decision D95), with macOS's own SSH server on this Mac: started for
# this check alone, reachable from this Mac alone (127.0.0.1), with keys made for the occasion, reading
# only. The Mac's own Remote Login and ~/.ssh stay as they are. In a corner of the screen; about a
# minute and a half.
#   scripts/check-servers.sh
# Needs scripts/fetch-open-films.sh, an unlocked screen, and to run outside a sandbox. TUNNEL_FRESH=1
# takes the program just built, and TUNNEL_LOOK=<folder> keeps pictures.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/check-app
work=$(cd "$(mktemp -d)" && pwd -P) log=$PWD/build/check-app/servers servers=()
clean() { for one in "${servers[@]:-}"; do [[ -z "$one" ]] || kill "$one" 2> /dev/null || true; done; rm -rf "$work"; }
trap clean EXIT
mkdir -p "$work/films" "$work/a"
cp "testdata/open-films/Tears of Steel (2012).mp4" "$work/films/"
for key in host other me; do ssh-keygen -q -t ed25519 -N "" -C test -f "$work/$key"; done
cp "$work/me.pub" "$work/allowed"
serve() { # its key, its port
  cat > "$work/server-$2" << END
Port $2
ListenAddress 127.0.0.1
HostKey $work/$1
PidFile none
AuthorizedKeysFile $work/allowed
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
StrictModes no
DisableForwarding yes
PermitTTY no
ForceCommand internal-sftp -R
Subsystem sftp internal-sftp -R
END
  /usr/sbin/sshd -D -f "$work/server-$2" -E "$work/server-$2.txt" & servers+=($!)
  disown
}
serve host 2299
serve other 2300
# Another computer that has taken the first one's place, for the check of a changed fingerprint.
cat > "$work/config" << END
Host changed
  HostName 127.0.0.1
  Port 2300
  HostKeyAlias [127.0.0.1]:2299
Host *
  IdentityFile $work/me
  IdentitiesOnly yes
  IdentityAgent none
END
# A server that wants a password: asks as ssh does, and lets nobody else in.
printf %s "$(uuidgen)" > "$work/word"
cat > "$work/ssh" << END
#!/bin/bash
[[ " \$* " == *" password.test "* ]] || exec /usr/bin/ssh "\$@"
if said=\$("\$SSH_ASKPASS" "anna@password.test's password: ") && [[ "\$said" == "\$(cat "$work/word")" ]]; then exec /usr/libexec/sftp-server -R; fi
echo "anna@password.test: Permission denied (publickey,password)." >&2
exit 255
END
chmod +x "$work/ssh"
ditto build/Tunnel.app "$work/a/Tunnel.app"
[[ -z "${TUNNEL_FRESH:-}" ]] || cp app/.build/release/Tunnel "$work/a/Tunnel.app/Contents/MacOS/Tunnel" # (just built, not yet packed)
[[ -z "${TUNNEL_FRESH:-}" ]] || cp app/Info.plist "$work/a/Tunnel.app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.check6" "$work/a/Tunnel.app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$work/a/Tunnel.app" 2> /dev/null
mkdir "$work/tmp"
code=0
TMPDIR="$work/tmp/" TUNNEL_SSH="$work/ssh" TUNNEL_SSH_CONFIG="$work/config" TUNNEL_PASS_FILE="$work/word" TUNNEL_FILMS="$work/films" \
  TUNNEL_SERVER="$(id -un)@127.0.0.1:2299$work/films" TUNNEL_PRINT="$(ssh-keygen -lf "$work/host.pub" | cut -d' ' -f2)" \
  TUNNEL_SELFTEST=library TUNNEL_PROBE=servers TUNNEL_TRACE=$log.trace TUNNEL_SLOT=${TUNNEL_SLOT:-1} \
  perl -e 'alarm 200; exec @ARGV' "$work/a/Tunnel.app/Contents/MacOS/Tunnel" > "$log.txt" 2>&1 || code=$?
passed=$(grep -c 'self-test PASS' "$log.txt" || true) failed=$(grep -c 'self-test FAIL' "$log.txt" || true)
if (( code == 0 && failed == 0 && passed > 0 )); then printf 'PASS  %-34s %s checks\n' servers "$passed"; else
  printf 'FAIL  %-34s %s passed, %s failed, ended with %s\n' servers "$passed" "$failed" "$code"
  grep -E 'FAIL|Fatal|crash' "$log.txt" | head -14 | cut -c1-260 | sed 's/^/      /' || true
  exit 1
fi
