#!/usr/bin/env bash
# DNS records of ahokkonen.dev in Cloudflare.
#
#   cf-dns.sh list
#   cf-dns.sh set <TYPE> <name> <content> [--proxied]   create, or update the record of that type and name
#   cf-dns.sh rm  <TYPE> <name>
#
# <name>: "house", "house.ahokkonen.dev" or "@" for the zone root.
# Token: $CLOUDFLARE_API_TOKEN, else the macOS keychain item "cloudflare-dns-ahokkonen-dev".
# In Claude Code cloud sessions the proxy adds the token itself: no variable is needed.
set -euo pipefail

ZONE_NAME=ahokkonen.dev
ZONE_ID=e2fc2b91427c136bcb86c318ef9a3e1e
API="https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records"

TOKEN="${CLOUDFLARE_API_TOKEN:-}"
if [ -z "$TOKEN" ] && command -v security >/dev/null; then
  TOKEN=$(security find-generic-password -s cloudflare-dns-ahokkonen-dev -w 2>/dev/null || true)
fi
AUTH=()
[ -n "$TOKEN" ] && AUTH=(-H "Authorization: Bearer $TOKEN")

die() { echo "!! $*" >&2; exit 1; }
cf() { # method url [json]
  local out
  out=$(curl -sS -X "$1" "$2" "${AUTH[@]}" -H 'Content-Type: application/json' ${3:+--data "$3"})
  python3 -c 'import json,sys
d=json.loads(sys.argv[1])
if not d.get("success"): sys.exit("Cloudflare: %s" % d.get("errors"))
print(json.dumps(d["result"]))' "$out"
}
fqdn() {
  case "$1" in
    @|"$ZONE_NAME") echo "$ZONE_NAME" ;;
    *."$ZONE_NAME") echo "$1" ;;
    *) echo "$1.$ZONE_NAME" ;;
  esac
}
find_id() { # type fqdn
  local r; r=$(cf GET "$API?type=$1&name=$2")
  printf '%s' "$r" | python3 -c 'import json,sys; r=json.load(sys.stdin); print(r[0]["id"] if r else "")'
}

cmd=${1:-}; shift || true
case "$cmd" in
  list)
    recs=$(cf GET "$API?per_page=500")
    printf '%s' "$recs" | python3 -c 'import json,sys
for r in sorted(json.load(sys.stdin), key=lambda r: (r["name"], r["type"])):
    print("%-6s %-40s %s%s" % (r["type"], r["name"], r["content"], "  [proxied]" if r.get("proxied") else ""))'
    ;;
  set)
    [ $# -ge 3 ] || die "usage: set <TYPE> <name> <content> [--proxied]"
    type=$(echo "$1" | tr a-z A-Z); name=$(fqdn "$2"); content=$3; proxied=false
    [ "${4:-}" = --proxied ] && proxied=true
    [ "$type" = TXT ] && [[ "$content" != \"* ]] && content="\"$content\""
    body=$(python3 -c 'import json,sys
t,n,c,p=sys.argv[1:]
b={"type":t,"name":n,"content":c,"ttl":1}
if t in ("A","AAAA","CNAME"): b["proxied"]= p=="true"
print(json.dumps(b))' "$type" "$name" "$content" "$proxied")
    id=$(find_id "$type" "$name")
    if [ -n "$id" ]; then cf PUT "$API/$id" "$body" >/dev/null; echo "updated $type $name"
    else cf POST "$API" "$body" >/dev/null; echo "created $type $name"; fi
    ;;
  rm)
    [ $# -eq 2 ] || die "usage: rm <TYPE> <name>"
    type=$(echo "$1" | tr a-z A-Z); name=$(fqdn "$2")
    id=$(find_id "$type" "$name"); [ -n "$id" ] || die "no $type record $name"
    cf DELETE "$API/$id" >/dev/null; echo "deleted $type $name"
    ;;
  *) sed -n '2,10p' "$0"; exit 1 ;;
esac
