#!/system/bin/sh
MODDIR=${0%/*}

until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done

# 开机成功，清零防卡开机计数
rm -f "$MODDIR/bootcount"

# Google LPA 回报「切换成功」比新配置文件真正加载早一两秒，电话应用会把切换误当成换了新卡，
# 每次切换都弹「SIM 卡已更改」。这个弹窗只通过 startActivitySafely 启动，禁用组件不会导致崩溃。
pm disable com.android.phone/com.android.simsettings.activity.dialog.SimChangedAlertDialog >/dev/null 2>&1

# 隐藏「SIM 和 eSIM 卡设置」里「SIM 卡」栏右上角的「更新」按钮：
# 用 FRRO（/data/resource-cache/*.frro）把 esim_update 置空，避免 /product/overlay 被 KernelSU 卸载挂载导致电话进程读不到。
if ! cmd overlay list com.android.phone 2>/dev/null | grep -q '\[x\] com\.android\.shell:nesim_hide_update'; then
    cmd overlay fabricate --target com.android.phone --name nesim_hide_update com.android.phone:string/esim_update 0x03 "" >/dev/null 2>&1
    cmd overlay enable com.android.shell:nesim_hide_update >/dev/null 2>&1
fi

# KernelSU 会给普通应用卸载模块挂载，LPA 进程就看不到 /system_ext 下的 APK。
# 把同一个 APK 装成系统应用的更新（放在 /data/app），保留特权权限。
sleep 10
CODE=$(dumpsys package com.google.android.euicc 2>/dev/null | grep -m1 'codePath=' | sed 's/.*codePath=//')
case "$CODE" in
    /data/app/*) ;;
    *)
        if [ -f "$MODDIR/lpa/EuiccGoogle.apk" ]; then
            cp -f "$MODDIR/lpa/EuiccGoogle.apk" /data/local/tmp/nesim_lpa.apk
            chmod 0644 /data/local/tmp/nesim_lpa.apk
            pm install -r /data/local/tmp/nesim_lpa.apk >/dev/null 2>&1
            rm -f /data/local/tmp/nesim_lpa.apk
        fi
        ;;
esac

# 控制中心「重新检测 SIM 卡」快捷开关应用：没装或版本更旧时安装
TILE_APK="$MODDIR/apps/SimRedetect.apk"
TILE_VER=1
CUR_VER=$(dumpsys package com.lucasjiang.simredetect 2>/dev/null | grep -m1 versionCode= | sed 's/.*versionCode=\([0-9]*\).*/\1/')
if [ -f "$TILE_APK" ] && { [ -z "$CUR_VER" ] || [ "$CUR_VER" -lt "$TILE_VER" ]; }; then
    cp -f "$TILE_APK" /data/local/tmp/nesim_tile.apk
    chmod 0644 /data/local/tmp/nesim_tile.apk
    pm install -r /data/local/tmp/nesim_tile.apk >/dev/null 2>&1
    rm -f /data/local/tmp/nesim_tile.apk
fi

# LSPosed Hook 应用：没装或版本更旧时安装
HOOK_APK="$MODDIR/apps/NativeEsimHook.apk"
HOOK_VER=2
CUR_HOOK_VER=$(dumpsys package com.lucasjiang.nativeesim.hook 2>/dev/null | grep -m1 versionCode= | sed 's/.*versionCode=\([0-9]*\).*/\1/')
if [ -f "$HOOK_APK" ] && { [ -z "$CUR_HOOK_VER" ] || [ "$CUR_HOOK_VER" -lt "$HOOK_VER" ]; }; then
    cp -f "$HOOK_APK" /data/local/tmp/nesim_hook.apk
    chmod 0644 /data/local/tmp/nesim_hook.apk
    pm install -r /data/local/tmp/nesim_hook.apk >/dev/null 2>&1
    rm -f /data/local/tmp/nesim_hook.apk
fi
