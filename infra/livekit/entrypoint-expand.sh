#!/bin/sh
# Expands `${VAR}` placeholders in LiveKit / Egress YAML templates at container startup
# (LiveKit Server does NOT interpolate shell variables in YAML natively).
set -eu

TEMPLATE="$1"
OUTPUT="$2"
shift 2

if [ ! -f "$TEMPLATE" ]; then
  echo "ERROR: Template file not found: $TEMPLATE" >&2
  exit 1
fi

# Literal fixed-string substitution via POSIX awk (no sed delimiter, & backreference, or YAML quote injection).
awk '
function yaml_escape(v,    out) {
  out = v
  gsub(/\\/, "\\\\", out)
  gsub(/"/, "\\\"", out)
  return out
}
function replace_literal(str, pat, val,    pos, plen, out) {
  plen = length(pat)
  out = ""
  while ((pos = index(str, pat)) > 0) {
    out = out substr(str, 1, pos - 1) val
    str = substr(str, pos + plen)
  }
  return out str
}
BEGIN {
  v_redis = yaml_escape(ENVIRON["REDIS_PASSWORD"])
  v_lk_key = yaml_escape(ENVIRON["LIVEKIT_API_KEY"])
  v_lk_sec = yaml_escape(ENVIRON["LIVEKIT_API_SECRET"])
  v_minio_u = yaml_escape(ENVIRON["MINIO_ROOT_USER"])
  v_minio_p = yaml_escape(ENVIRON["MINIO_ROOT_PASSWORD"])
}
{
  line = $0
  line = replace_literal(line, "${REDIS_PASSWORD}", v_redis)
  line = replace_literal(line, "${LIVEKIT_API_KEY}", v_lk_key)
  line = replace_literal(line, "${LIVEKIT_API_SECRET}", v_lk_sec)
  line = replace_literal(line, "${MINIO_ROOT_USER}", v_minio_u)
  line = replace_literal(line, "${MINIO_ROOT_PASSWORD}", v_minio_p)
  print line
}' "$TEMPLATE" > "$OUTPUT"

exec "$@"
