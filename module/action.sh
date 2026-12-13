#!/system/bin/sh
# 重新检测两个卡槽：热插拔换卡后卡没出来时使用，不用重启手机。
# 依次给卡 1、卡 2 断电再上电（ITelephony.setSimPowerStateForSlot，本机 ROM 上事务编号 185），
# 上电时基带会重新检测卡槽。每个卡槽会断网几秒。

for s in 0 1; do
    n=$((s + 1))
    echo "- 卡 $n 断电"
    service call phone 185 i32 $s i32 0 >/dev/null 2>&1
    sleep 3
    echo "- 卡 $n 上电"
    service call phone 185 i32 $s i32 1 >/dev/null 2>&1
    sleep 3
done

sleep 3
echo "- 当前卡状态：$(getprop gsm.sim.state)"
echo "- 完成（LOADED 表示已识别；如果仍是 ABSENT，请检查卡是否插好，或重启手机）"
