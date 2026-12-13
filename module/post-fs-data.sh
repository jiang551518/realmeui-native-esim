#!/system/bin/sh
# 防卡开机：连续两次没能开机完成就禁用本模块（下次开机生效）
MODDIR=${0%/*}
COUNT_FILE="$MODDIR/bootcount"

n=$(cat "$COUNT_FILE" 2>/dev/null)
case "$n" in ''|*[!0-9]*) n=0 ;; esac
n=$((n + 1))
echo "$n" > "$COUNT_FILE"

if [ "$n" -ge 2 ]; then
    touch "$MODDIR/disable"
    rm -f "$COUNT_FILE"
fi
