#!/system/bin/sh
# 卸载模块时，开机完成后移除 service.sh 装进 /data/app 的 LPA、快捷开关与 LSPosed Hook
(
    until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
    sleep 5
    pm uninstall com.google.android.euicc >/dev/null 2>&1
    pm uninstall com.lucasjiang.simredetect >/dev/null 2>&1
    pm uninstall com.lucasjiang.nativeesim.hook >/dev/null 2>&1
    settings delete system esim_switch_status >/dev/null 2>&1
    pm enable com.android.phone/com.android.simsettings.activity.dialog.SimChangedAlertDialog >/dev/null 2>&1
    cmd overlay disable com.android.shell:nesim_hide_update >/dev/null 2>&1
    cmd overlay erase com.android.shell:nesim_hide_update >/dev/null 2>&1
) &
