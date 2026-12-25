#!/bin/sh
# Lightweight persistent health logger for UFI001C (power/thermal/wifi diagnostics)
LOG=/root/logs/health.log
MAXBYTES=5242880
INTERVAL=10
mkdir -p /root/logs

sample() {
  ts=$(date +%s)
  human=$(date '+%Y-%m-%d %H:%M:%S')
  uptime=$(cut -d' ' -f1 /proc/uptime 2>/dev/null)
  boot=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
  temps=""
  for z in /sys/class/thermal/thermal_zone*; do
    [ -d "$z" ] || continue
    t=$(cat "$z/type" 2>/dev/null)
    v=$(cat "$z/temp" 2>/dev/null)
    [ -n "$t" ] && temps="$temps ${t}=${v}"
  done
  regs=""
  for r in /sys/class/regulator/regulator.*; do
    [ -d "$r" ] || continue
    s=$(cat "$r/state" 2>/dev/null)
    [ "$s" = "enabled" ] || continue
    n=$(cat "$r/name" 2>/dev/null)
    v=$(cat "$r/microvolts" 2>/dev/null)
    regs="$regs ${n}=${v}"
  done
  netdev=$(awk '/wwan0:|tun0:|br-lan:/{gsub(":","",$1); printf " %s_rx=%s %s_tx=%s", $1,$2,$1,$10}' /proc/net/dev 2>/dev/null)
  sta=$(iw dev phy0-ap0 station dump 2>/dev/null | awk '
    function emit() {
      if(mac!="")
        printf " %s(sig=%s,retry=%s,fail=%s,inact=%s,txbps=%s,txmcs=%s,rxbps=%s,rxmcs=%s)", mac,sig,retry,fail,inact,txbps,txmcs,rxbps,rxmcs
    }
    /^Station / { emit(); mac=$2; sig=retry=fail=inact=txbps=txmcs=rxbps=rxmcs=""; next }
    /signal:/ && sig=="" { sig=$2 }
    /tx retries:/ { retry=$3 }
    /tx failed:/ { fail=$3 }
    /inactive time:/ { inact=$3 }
    /tx bitrate:/ { txbps=$3; txmcs=($5=="MCS"?$6:"") }
    /rx bitrate:/ { rxbps=$3; rxmcs=($5=="MCS"?$6:"") }
    END { emit() }
  ')
  printf 'ts=%s time="%s" uptime=%s boot=%s temps="%s" regs="%s" netdev="%s" sta="%s"\n' \
    "$ts" "$human" "$uptime" "$boot" "${temps# }" "${regs# }" "${netdev# }" "${sta# }" >> "$LOG"
}

i=0
while :; do
  sample
  i=$((i + 1))
  if [ $((i % 6)) -eq 0 ]; then sync; fi
  if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null)" -ge "$MAXBYTES" ]; then
    mv -f "$LOG" "$LOG.1"
  fi
  sleep "$INTERVAL"
done
