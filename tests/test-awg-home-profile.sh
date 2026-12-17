#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT HUP INT TERM
sed -n '/^write_awg_client_options() {/,/^}/p; /^render_home_profile() {/,/^}/p' root/usr/bin/mandarin-vpn > "$T/functions"
grep -Fq 'write_awg_client_options "$target"' root/usr/bin/mandarin-vpn
grep -Fq 'render_home_profile "/etc/mandarin-vpn/clients/$iface/$client.conf"' root/usr/bin/mandarin-vpn
uci_get() {
    case "$1" in
      network.awg_home.mtu) echo 1280 ;;
      network.awg_home.awg_jc) echo 4 ;;
      network.awg_home.awg_s1) echo 12 ;;
      network.awg_home.awg_s3) [ "${LEGACY:-0}" = 1 ] || echo 20 ;;
      network.awg_home.awg_i1) [ "${LEGACY:-0}" = 1 ] || echo '<b 0xdeadbeef>' ;;
      network.awg_home.awg_header_protection_key) [ "${LEGACY:-0}" = 1 ] || echo 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=' ;;
      network.awg_home.awg_random_trailers) [ "${LEGACY:-0}" = 1 ] || echo 1 ;;
      network.awg_home.awg_disable_cookies) [ "${LEGACY:-0}" = 1 ] || echo 0 ;;
    esac
}
fail() { echo "FAIL: $1" >&2; exit 1; }
client_profile() { cat "$1"; }
. "$T/functions"
write_awg_client_options awg_home > "$T/opts"
for val in 'MTU = 1280' 'Jc = 4' 'S3 = 20' 'I1 = <b 0xdeadbeef>' 'RandomTrailers = on' 'DisableCookies = off'; do
    grep -Fxq "$val" "$T/opts" || { echo "Missing $val" >&2; exit 1; }
done
cat > "$T/original" <<'EOF'
[Interface]
PrivateKey = OLD_PRIVATE_KEY
Address = 10.20.24.4/32
DNS = 10.20.24.1
Jc = 1
S1 = 0

[Peer]
PublicKey = SERVER_PUBLIC
PresharedKey = CLIENT_PSK
Endpoint = vpn.example.test:51820
AllowedIPs = 0.0.0.0/0
EOF
cp "$T/original" "$T/backup"
render_home_profile "$T/original" > "$T/export"
cmp "$T/original" "$T/backup"
grep -Fxq 'Jc = 4' "$T/export"
[ "$(grep -c '^Jc = ' "$T/export")" -eq 1 ]
grep -Fxq 'PrivateKey = OLD_PRIVATE_KEY' "$T/export"
grep -Fxq 'PresharedKey = CLIENT_PSK' "$T/export"
grep -Fxq 'Endpoint = vpn.example.test:51820' "$T/export"
LEGACY=1; export LEGACY
write_awg_client_options awg_home > "$T/legacy"
! grep -Eq '^(S3|I1|HeaderProtectionKey|RandomTrailers|DisableCookies) =' "$T/legacy"
echo 'AWG Home profile regression test passed'
