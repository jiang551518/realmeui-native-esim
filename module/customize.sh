#!/system/bin/sh
# 原生可插拔 eSIM —— 安装脚本

SKIPUNZIP=0

# 补丁是针对这一个 telephony-common.jar 做的，系统换了就不能用
ORIG_SHA256=18bdeccd956d708a156b3a7471dd7cc6e563f7eb9c52bb77de738aff3b96466a
# 本模块已生效时，系统里看到的是补丁版（更新模块时会遇到）
PATCHED_SHA256=$(sha256sum "$MODPATH/system/framework/telephony-common.jar" 2>/dev/null | cut -d' ' -f1)
EXPECT_BUILD="RMX6699_16.0.10.500(CN01)"

ui_print "- 原生可插拔 eSIM"
ui_print "  系统版本：$(getprop ro.build.display.id)"

CUR=$(sha256sum /system/framework/telephony-common.jar 2>/dev/null | cut -d' ' -f1)
# 旧版本模块的补丁 jar（1.0/1.1、1.2–1.4、1.5–1.6）
OLD_PATCHED_SHA256="92ad19074723fc4711ae9ecfa5458649d26b2fa890a065a78e2480cd7806ad27 a72c3efd5ce717abfdd9c7c00cc5ee29d84dce376ff9e4d00f5a5fa4ec9d0952 84038d6df1a5fa7bb1516416a36e80f1982367bc76e89d1a9243fe692ba720b7"
case " $ORIG_SHA256 $PATCHED_SHA256 $OLD_PATCHED_SHA256 " in
    *" $CUR "*) JAR_OK=1 ;;
    *) JAR_OK=0 ;;
esac
if [ "$JAR_OK" != "1" ]; then
    ui_print "! 本机 telephony-common.jar 与打补丁时的原件不一致"
    ui_print "! 补丁只适配 $EXPECT_BUILD，系统更新后需要重新制作"
    abort "! 已中止安装，系统未做任何改动"
fi
ui_print "  telephony-common.jar 校验通过"

# oplus-telephony-common.jar（eSIM 命名补丁）同样只适配这一版
OPLUS_ORIG_SHA256=a627b4fdada63b85077382470d6427378243eca9478e8ba3d3e0e5c8254b9fd2
OPLUS_PATCHED_SHA256=$(sha256sum "$MODPATH/system/system_ext/framework/oplus-telephony-common.jar" 2>/dev/null | cut -d' ' -f1)
CUR=$(sha256sum /system_ext/framework/oplus-telephony-common.jar 2>/dev/null | cut -d' ' -f1)
# 1.4–1.5 版的补丁 jar
OPLUS_OLD_PATCHED_SHA256=4567da7e991f852ddf2472a9d5b4745c3acef1f74939db6e336e6d83bbed0736
if [ "$CUR" != "$OPLUS_ORIG_SHA256" ] && [ "$CUR" != "$OPLUS_PATCHED_SHA256" ] && [ "$CUR" != "$OPLUS_OLD_PATCHED_SHA256" ]; then
    ui_print "! 本机 oplus-telephony-common.jar 与打补丁时的原件不一致"
    abort "! 已中止安装，系统未做任何改动"
fi
ui_print "  oplus-telephony-common.jar 校验通过"

set_perm_recursive "$MODPATH/system" 0 0 0755 0644
for f in \
    "$MODPATH/system/framework/telephony-common.jar" \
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
ui_print "  连续两次开机失败会自动禁用本模块"
