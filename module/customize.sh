#!/system/bin/sh
# 原生可插拔 eSIM（LSPosed 版）—— 安装脚本

SKIPUNZIP=0

ui_print "- 原生可插拔 eSIM（LSPosed 版）"
ui_print "  系统版本：$(getprop ro.build.display.id)"
ui_print "  本版本不替换 /system/framework 和 boot.oat"

set_perm_recursive "$MODPATH/system" 0 0 0755 0644
for f in \
    "$MODPATH/system/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk" \
    "$MODPATH/system/system_ext/etc/permissions/privapp_whitelist_com.google.android.euicc.xml" \
    "$MODPATH/system/system_ext/etc/permissions/euicc-restoration.xml" \
    "$MODPATH/system/system_ext/etc/default-permissions/default-permissions-euicc.xml"
do
    chcon u:object_r:system_file:s0 "$f" 2>/dev/null
done

# LPA 的数据目录副本：KernelSU 会对普通应用卸载模块挂载，
# 开机后由 service.sh 把它装成系统应用的更新，保证 LPA 进程能读到自己的 APK
mkdir -p "$MODPATH/lpa"
cp -f "$MODPATH/system/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk" "$MODPATH/lpa/EuiccGoogle.apk"

rm -f "$MODPATH/bootcount"

ui_print "  补丁卡槽：卡 2（可在 system.prop 里改）"
ui_print "  请在 LSPosed 管理器中启用「原生可插拔 eSIM Hook」（作用域：电话服务）"
