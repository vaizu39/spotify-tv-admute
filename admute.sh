#!/system/bin/sh
# Spotify TV ad auto-muter for Android STB (runs locally via shell; no persistent ADB required).
# Usage: adb shell "nohup sh /data/local/tmp/admute.sh >/dev/null 2>&1 &"

METHOD=${METHOD:-service}             # service | media
PKG=${PKG:-com.spotify.tv.android}
STREAM=${STREAM:-3}
POLL=${POLL:-0.2}
CLEAR_NEEDED=${CLEAR_NEEDED:-4}
FADE_STEPS=${FADE_STEPS:-5}
FADE_DELAY=${FADE_DELAY:-0.25}
DIR=${DIR:-/data/local/tmp}
STOPFILE=${STOPFILE:-$DIR/admute.stop}
PIDFILE=${PIDFILE:-$DIR/admute.pid}
LOG=${LOG:-$DIR/admute.log}
TRACKLOG=${TRACKLOG:-$DIR/tracks.log}
CAPTURE_ADS=${CAPTURE_ADS:-1}         # 1 = record unique metadata changes, 0 = disabled
AD_PATTERNS=${AD_PATTERNS:-", Spotify, "}
AD_PATTERNS_FILE=${AD_PATTERNS_FILE:-$DIR/ad_patterns.txt} # default: daftar sponsor di /data/local/tmp

if [ "$METHOD" = "media" ]; then
  FADE_STEPS=2
  FADE_DELAY=0
fi

# Prevent duplicate instances
if [ -f "$PIDFILE" ]; then
  OLD_PID=$(cat "$PIDFILE" 2>/dev/null)
  if [ -n "$OLD_PID" ] && kill -0 "$OLD_PID" 2>/dev/null; then
    echo "admute is already running (pid $OLD_PID)."
    exit 0
  fi
fi

printf '%s\n' "$$" > "$PIDFILE"
rm -f "$STOPFILE"

setvol() {
  if [ "$METHOD" = "service" ]; then
    service call audio 7 i32 "$STREAM" i32 "$1" i32 0 s16 com.android.shell >/dev/null 2>&1
  else
    media volume --stream "$STREAM" --set "$1" >/dev/null 2>&1
  fi
}

getvol() {
  media volume --stream "$STREAM" --get 2>/dev/null | sed -n 's/.*volume is \([0-9]*\).*/\1/p'
}

get_meta() {
  dumpsys media_session 2>/dev/null | grep -F "metadata:" | head -n 1
}

matches_pattern_list() {
  META_VAL="$1"
  LIST_VAL="$2"
  SEP="$3"
  [ -z "$META_VAL" ] && return 1
  [ -z "$LIST_VAL" ] && return 1

  OLD_IFS="$IFS"
  IFS="$SEP"
  for PAT in $LIST_VAL; do
    PAT=$(printf '%s' "$PAT" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    [ -z "$PAT" ] && continue
    if printf '%s' "$META_VAL" | grep -F -q "$PAT"; then
      IFS="$OLD_IFS"
      return 0
    fi
  done
  IFS="$OLD_IFS"
  return 1
}

is_ad_meta() {
  META_VAL="$1"
  if matches_pattern_list "$META_VAL" "$AD_PATTERNS" "|"; then
    return 0
  fi
  if [ -n "$AD_PATTERNS_FILE" ] && [ -r "$AD_PATTERNS_FILE" ]; then
    while IFS= read -r LINE || [ -n "$LINE" ]; do
      LINE=$(printf '%s' "$LINE" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
      case "$LINE" in
        ""|\#*) continue ;;
      esac
      if printf '%s' "$META_VAL" | grep -F -q "$LINE"; then
        return 0
      fi
    done < "$AD_PATTERNS_FILE"
  fi
  return 1
}

capture_meta() {
  META_VAL="$1"
  [ "$CAPTURE_ADS" != "1" ] && return 0
  [ -z "$META_VAL" ] && return 0
  if [ "$META_VAL" != "$LAST_META" ]; then
    TAG="TRACK"
    is_ad_meta "$META_VAL" && TAG="AD_CANDIDATE"
    printf '%s | %s | %s\n' "$(date '+%H:%M:%S')" "$TAG" "$META_VAL" >> "$TRACKLOG"
    LAST_META="$META_VAL"
  fi
}

fadein() {
  T="$1"
  PREV=0
  I=1
  while [ "$I" -le "$FADE_STEPS" ]; do
    V=$(( (T * I + FADE_STEPS / 2) / FADE_STEPS ))
    if [ "$V" -gt "$PREV" ]; then
      setvol "$V"
      PREV="$V"
      [ "$I" -lt "$FADE_STEPS" ] && sleep "$FADE_DELAY"
    fi
    I=$((I + 1))
  done
  [ "$PREV" -ne "$T" ] && setvol "$T"
}

cleanup() {
  [ -n "$SAVED" ] && setvol "$SAVED"
  printf '%s stopped\n' "$(date '+%H:%M:%S')" >> "$LOG"
  if [ -f "$PIDFILE" ] && [ "$(cat "$PIDFILE" 2>/dev/null)" = "$$" ]; then
    rm -f "$PIDFILE"
  fi
}
trap cleanup EXIT

CUR=$(getvol)
if [ -z "$CUR" ] || [ "$CUR" -le 0 ]; then
  printf '%s error: unable to read non-zero volume\n' "$(date '+%H:%M:%S')" >> "$LOG"
  exit 1
fi

SAVED=""
CLEAR=0
LAST_META=""
printf '%s started method=%s volume=%s capture=%s\n' "$(date '+%H:%M:%S')" "$METHOD" "$CUR" "$CAPTURE_ADS" >> "$LOG"

while [ ! -f "$STOPFILE" ]; do
  META=$(get_meta)
  capture_meta "$META"

  if is_ad_meta "$META"; then
    CLEAR=0
    if [ -z "$SAVED" ]; then
      SAVED="$CUR"
      setvol 0
      printf '%s [AD] %s -> 0\n' "$(date '+%H:%M:%S')" "$SAVED" >> "$LOG"
    fi
  elif [ -n "$SAVED" ]; then
    CLEAR=$((CLEAR + 1))
    if [ "$CLEAR" -ge "$CLEAR_NEEDED" ]; then
      printf '%s [TRACK] fade-in 0 -> %s\n' "$(date '+%H:%M:%S')" "$SAVED" >> "$LOG"
      fadein "$SAVED"
      SAVED=""
      CLEAR=0
    fi
  fi
  sleep "$POLL"
done