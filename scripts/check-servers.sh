#!/bin/bash
# Checks films on an SFTP server (decision D95), and folders on one in the library (D97), with macOS's own SSH
# server on this Mac: started for this check alone, reachable from this Mac alone (127.0.0.1), with keys made for
# the occasion, reading only; and the same on pretend FTP servers (D98, scripts/pretend-ftp.py). The Mac's own Remote
# Login, ~/.ssh and keychain stay as they are: passwords go to a keychain made for the check. Three copies side by
# side in a corner of the screen; about a minute and a half.
#   scripts/check-servers.sh [servers] [server-library] [server-ftp]
# Needs scripts/fetch-open-films.sh, an unlocked screen, and to run outside a sandbox. TUNNEL_FRESH=1
# takes the program just built, and TUNNEL_LOOK=<folder> keeps pictures.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/check-app
work=$(cd "$(mktemp -d)" && pwd -P) servers=()
chains=$(security list-keychains)
clean() {
  for one in "${servers[@]:-}"; do [[ -z "$one" ]] || kill "$one" 2> /dev/null || true; done
  for chain in "$work"/*/test.keychain; do [[ ! -e "$chain" ]] || security delete-keychain "$chain" 2> /dev/null || true; done
  chmod -R u+rwx "$work"; rm -rf "$work"
  [[ "$(security list-keychains)" == "$chains" ]] || echo "FAIL  the Mac's list of keychains isn't what it was"
}
trap clean EXIT
parts=("$@"); (( $# )) || parts=(servers server-library server-ftp)
mkdir -p "$work/films" "$work/shelf/Films/@eaDir" "$work/shelf/Films/.trash" "$work/shelf/Shows/Lighthouse/Season 1" "$work/shelf/Locked" "$work/spare"
cp "testdata/open-films/Tears of Steel (2012).mp4" "$work/films/"
# A small library: films with notes, artwork and subtitles beside them, a show, and what a NAS leaves lying about.
clips=testdata/library/Films beside=testdata/disc-subs shelf=$work/shelf
cp -p $clips/* "$shelf/Films/"
for kind in en.srt en.sup idx sub; do cp -p $beside/Beside.$kind "$shelf/Films/Saltwater (2019).$kind"; done
cp -p "$beside/Text.mp4" "$shelf/Shows/Lighthouse/Season 1/Lighthouse S01E01.mp4"
cp -p "$beside/WebVTT.mkv" "$shelf/Shows/Lighthouse/Season 1/Lighthouse S01E02.mkv"
cp -p "$beside/DivX.avi" "$shelf/Locked/Behind (2001).mkv"
cp -p "$beside/DivX.avi" "$shelf/Films/@eaDir/Tiny (2000).avi"; cp -p "$beside/DivX.avi" "$shelf/Films/.trash/Old (1999).avi"
cp -p "$beside/Blu-ray.mkv" "$work/spare/Late Arrival (2021).mkv"
ln -s .. "$shelf/Films/Round in circles"
for a in {1..20}; do for b in {1..20}; do mkdir -p "$work/spare/many/$a/$b"; for c in 1 2 3 4 5; do echo x > "$work/spare/many/$a/$b/Film $a-$b-$c.mkv"; done; done; done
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
PerSourcePenalties no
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
Host nas.local
  HostName 127.0.0.1
  Port 2299
Host *
  IdentityFile $work/me
  IdentitiesOnly yes
  IdentityAgent none
END
# A server that wants a password: asks as ssh does, and lets nobody else in. And one that's switched off, for a while.
cat > "$work/ssh" << END
#!/bin/bash
if [[ -e "\${TUNNEL_DOWN:-/nowhere}" ]]; then echo "ssh: connect to host nas.local port 22: Connection refused" >&2; exit 255; fi
if [[ " \$* " == *" code.test "* ]]; then # it wants a code as well, and says only at the end whether both were right
  printf x >> "\$TUNNEL_PASS_FILE.knocks"
  SSH_ASKPASS_PROMPT=none "\$SSH_ASKPASS" "Confirm user presence for key ED25519-SK"
  said=\$("\$SSH_ASKPASS" "(anna@code.test) Password: ") && code=\$("\$SSH_ASKPASS" "(anna@code.test) Verification code: ") &&
    [[ "\$said" == "\$(cat "\$TUNNEL_PASS_FILE")" && "\$code" == "\$(cat "\$TUNNEL_PASS_FILE.code")" ]] && exec /usr/libexec/sftp-server -R
  echo "anna@code.test: Permission denied (keyboard-interactive)." >&2
  exit 255
fi
[[ " \$* " == *" password.test "* ]] || exec /usr/bin/ssh "\$@"
if said=\$("\$SSH_ASKPASS" "anna@password.test's password: ") && [[ "\$said" == "\$(cat "\$TUNNEL_PASS_FILE")" ]]; then exec /usr/libexec/sftp-server -R; fi
echo "anna@password.test: Permission denied (publickey,password)." >&2
exit 255
END
chmod +x "$work/ssh"

# FTP servers, for a copy of its own: protected, with a certificate it made itself; open, with only the old lists;
# one that lets anybody in, one at a time; one that's protected from the first word on; one whose second connection
# never comes; and another certificate, for a server that isn't the one it was.
harbour=$work/harbour
if [[ " ${parts[*]} " == *" server-ftp "* ]]; then
  cp -Rp "$shelf" "$harbour"
  mkdir -p "$work/server-ftp/ftp"
  word=$work/server-ftp/word ftp=$work/server-ftp/ftp
  printf %s "$(uuidgen)" > "$word"
  for one in cert new; do openssl req -x509 -newkey rsa:2048 -nodes -keyout "$work/$one.key" -out "$work/$one.pem" -days 30 -subj /CN=nas 2> /dev/null; done
  float() { local port=$1 log=$2; shift 2; python3 scripts/pretend-ftp.py "$work" "$port" "$ftp/$log" "$@" > /dev/null 2> "$ftp/$log.err" & servers+=($!); disown; }
  float 2411 safe --same --cert "$work/cert.pem" --key "$work/cert.key" --user anna --word-file "$word"
  float 2412 plain --list --idle 2 --user anna --word-file "$word"
  float 2413 anybody --windows --list --most 1 --no-sizes
  float 2414 early --implicit --cert "$work/cert.pem" --key "$work/cert.key" --user anna --word-file "$word"
  float 2415 shut --shut-passive --user anna --word-file "$word"
  float 2417 start --no-rest --user anna --word-file "$word"
  float 2416 new --cert "$work/new.pem" --key "$work/new.key" --user anna --word-file "$word"
fi

print() { ssh-keygen -lf "$work/$1.pub" | cut -d' ' -f2; }
run() { # which of the two, and which slot in the corner
  local app=$work/$1/Tunnel.app log=$PWD/build/check-app/$1 code=0 passed failed
  mkdir -p "$work/$1/tmp"
  security create-keychain -p test "$work/$1/test.keychain"
  security set-keychain-settings "$work/$1/test.keychain" # (stays open)
  security unlock-keychain -p test "$work/$1/test.keychain"
  ditto build/Tunnel.app "$app"
  [[ -z "${TUNNEL_FRESH:-}" ]] || cp app/.build/release/Tunnel "$app/Contents/MacOS/Tunnel" # (just built, not yet packed)
  [[ -z "${TUNNEL_FRESH:-}" ]] || cp app/Info.plist "$app/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.check6$2" "$app/Contents/Info.plist"
  codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$app" 2> /dev/null
  [[ -e "$work/$1/word" ]] || printf %s "$(uuidgen)" > "$work/$1/word"
  TMPDIR="$work/$1/tmp/" TUNNEL_TEST_SPACE=$1 TUNNEL_SSH="$work/ssh" TUNNEL_SSH_CONFIG="$work/config" TUNNEL_PASS_FILE="$work/$1/word" TUNNEL_FILMS="$work/films" \
    TUNNEL_SERVER="$(id -un)@127.0.0.1:2299$work/films" TUNNEL_PRINT="$(print host)" TUNNEL_OTHER_PRINT="$(print other)" \
    TUNNEL_SHELF=$shelf TUNNEL_SPARE=$work/spare TUNNEL_USER="$(id -un)" TUNNEL_DOWN="$work/$1/down" TUNNEL_KEYCHAIN="$work/$1/test.keychain" \
    TUNNEL_HARBOUR=$harbour TUNNEL_FTP="$work/$1/ftp" TUNNEL_EARLY_PORT=2414 TUNNEL_FTP_PRINT="$(openssl x509 -in "$work/cert.pem" -noout -fingerprint -sha256 2> /dev/null | cut -d= -f2)" \
    TUNNEL_SELFTEST=library TUNNEL_PROBE=$1 TUNNEL_TRACE=$log.trace TUNNEL_SLOT=$2 \
    perl -e 'alarm 200; exec @ARGV' "$app/Contents/MacOS/Tunnel" > "$log.txt" 2>&1 || code=$?
  passed=$(grep -c 'self-test PASS' "$log.txt" || true) failed=$(grep -c 'self-test FAIL' "$log.txt" || true)
  if (( code == 0 && failed == 0 && passed > 0 )); then printf 'PASS  %-34s %s checks\n' "$1" "$passed"; return; fi
  printf 'FAIL  %-34s %s passed, %s failed, ended with %s\n' "$1" "$passed" "$failed" "$code"
  grep -E 'FAIL|Fatal|crash' "$log.txt" | head -14 | cut -c1-260 | sed 's/^/      /' || true
  return 1
}
jobs=() all=0
for at in "${!parts[@]}"; do run "${parts[$at]}" "$at" & jobs+=($!); done
for job in "${jobs[@]}"; do wait "$job" || all=1; done
exit $all
