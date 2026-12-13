# 从原版系统文件制作模块

仓库里只有脚本和补丁，下面这些二进制需要从**你自己手机上的原版文件**生成，放进 `module/` 后再打包：

```
module/system/framework/telephony-common.jar                 补丁版
module/system/system_ext/framework/oplus-telephony-common.jar 补丁版
module/system/framework/arm64/   boot.{art,oat,vdex}、boot-framework-adservices.{art,oat,vdex}
module/system/framework/ocomp/arm64/   同上
module/system/framework/oat/arm64/     system_server 类路径各 jar 的 odex/vdex/art
module/system/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk
module/apps/SimRedetect.apk          快捷开关应用（由 simredetect/ 构建）
```

需要：已 root（KernelSU / Magisk）的手机、adb、Java 17+、[apktool](https://github.com/iBotPeaches/Apktool)（自带 smali/baksmali 和 aapt2）、
可选 [jadx](https://github.com/skylot/jadx)（核对补丁）、Python 3。

下面的命令假设 `D=<adb 序列号>`，`APKTOOL=apktool.jar` 的路径。

## 1. 拉取原版文件

```bash
adb -s $D pull /system/framework/telephony-common.jar orig-telephony-common.jar
adb -s $D pull /system_ext/framework/oplus-telephony-common.jar orig-oplus-telephony-common.jar
sha256sum orig-*.jar
```

把两个原版 jar 的 SHA-256 填进 `module/customize.sh` 的 `ORIG_SHA256` 和 `OPLUS_ORIG_SHA256`
（仓库里的值对应 `RMX6699_16.0.10.500(CN01)`）。

## 2. 打补丁

```bash
java -jar $APKTOOL d -f -r -o tc orig-telephony-common.jar
cd tc && patch -p1 < ../patches/telephony-common/UiccSlot.smali.diff \
      && patch -p1 < '../patches/telephony-common/EuiccCard$1.smali.diff' \
      && patch -p1 < ../patches/telephony-common/SubscriptionManagerService.smali.diff && cd ..
java -jar $APKTOOL b -f -o tc-built.jar tc
unzip -o tc-built.jar classes.dex -d tc-dex
python3 tools/repack_jar.py orig-telephony-common.jar tc-dex/classes.dex telephony-common.jar

java -jar $APKTOOL d -f -r -o otc orig-oplus-telephony-common.jar
cd otc && patch -p1 < ../patches/oplus-telephony-common/OplusUiccManagerImpl.smali.diff && cd ..
java -jar $APKTOOL b -f -o otc-built.jar otc
unzip -o otc-built.jar classes.dex -d otc-dex
python3 tools/repack_jar.py orig-oplus-telephony-common.jar otc-dex/classes.dex oplus-telephony-common.jar
```

diff 是针对这一版 ROM 反汇编出来的 smali 做的，版本不同时 `patch` 可能对不上，需要照着 diff 的意思手工改（改动点见 README 的表格）。
建议用 jadx 反编译新 dex 核对一遍。

`repack_jar.py` 保持原 jar 的条目顺序和压缩方式，`classes.dex` 不压缩并 4 字节对齐，和系统原版一致。

## 3. 在手机上编译启动镜像和 system_server 产物

odrefresh 必须看到补丁版 jar 才能编出匹配的产物。用临时绑定挂载把补丁版 jar 盖到系统路径上（只在当前挂载命名空间，编完立刻卸载），
产物输出到单独目录，不碰系统正在用的文件：

```bash
adb -s $D push telephony-common.jar /data/local/tmp/nesim_tc.jar
adb -s $D shell 'su -mm -c "
  chmod 644 /data/local/tmp/nesim_tc.jar
  chcon u:object_r:system_file:s0 /data/local/tmp/nesim_tc.jar
  mount --bind /data/local/tmp/nesim_tc.jar /system/framework/telephony-common.jar
  /apex/com.android.art/bin/odrefresh --dalvik-cache=nesim --force-compile
  umount /system/framework/telephony-common.jar
  cd /data/misc/apexdata/com.android.art/nesim && tar cf /data/local/tmp/nesim_odr.tar arm64
  chmod 644 /data/local/tmp/nesim_odr.tar
  rm -rf /data/misc/apexdata/com.android.art/nesim /data/local/tmp/nesim_tc.jar"'
adb -s $D pull /data/local/tmp/nesim_odr.tar && adb -s $D shell rm /data/local/tmp/nesim_odr.tar
tar xf nesim_odr.tar
```

odrefresh 退出码 80 表示编译成功。可以先用 `dalvikvm64 -Xnoimage-dex2oat -verbose:image -Ximage:<目录>/boot.art:<目录>/boot-framework-adservices.art ...`
（同样在绑定挂载下）确认新镜像能完整加载，再继续。

放进模块：

```bash
M=module/system/framework
mkdir -p $M/arm64 $M/ocomp/arm64 $M/oat/arm64
for f in boot.art boot.oat boot.vdex boot-framework-adservices.art boot-framework-adservices.oat boot-framework-adservices.vdex; do
  cp arm64/$f $M/arm64/; cp arm64/$f $M/ocomp/arm64/
done
# system 下的 jar：system@framework@services.jar@classes.odex -> services.odex
for f in arm64/system@framework@*; do
  n=${f#arm64/system@framework@}; n=${n%.jar@classes.*}.${f##*.}
  cp "$f" $M/oat/arm64/$n
done
cp arm64/apex@* $M/oat/arm64/
cp telephony-common.jar $M/
mkdir -p module/system/system_ext/framework && cp oplus-telephony-common.jar module/system/system_ext/framework/
```

## 4. EuiccGoogle

把与系统大版本匹配的 Google eSIM 管理程序（包名 `com.google.android.euicc`）放到
`module/system/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk`。本项目测试用的是 ColorOS 16 对应的
`D.2.1.804021718-gms`。

## 5. 快捷开关应用

```bash
java -jar $APKTOOL b -f -o simredetect/unsigned.apk simredetect/src
cp simredetect/unsigned.apk SimRedetect.apk
jarsigner -keystore <你的 keystore> -sigalg SHA256withRSA -digestalg SHA-256 SimRedetect.apk <alias>
mkdir -p module/apps && cp SimRedetect.apk module/apps/
```

应用 `targetSdkVersion` 是 29，只用 v1（jarsigner）签名即可安装。升级时必须用同一个密钥签名；
改了版本号要同步改 `module/service.sh` 里的 `TILE_VER`。

## 6. 打包

```bash
cd module && zip -r ../native-esim.zip META-INF module.prop system.prop customize.sh post-fs-data.sh service.sh uninstall.sh action.sh apps system
```

## 换机型 / 换版本时还要检查的

- `action.sh` 里的 `service call phone 185`（`ITelephony.setSimPowerStateForSlot` 的事务编号）随 ROM 变化，
  从 `framework.jar` 里 `com.android.internal.telephony.ITelephony$Stub` 的 `TRANSACTION_setSimPowerStateForSlot` 查。
- OPLUS 的 zygote_ocomp（`/system/framework/ocomp/`）不一定每个机型都有。
- `system.prop` 里的 OPLUS 属性名在其他版本上可能不同。
