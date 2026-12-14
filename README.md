# realme UI 原生可插拔 eSIM

让插在实体卡槽里的**可写 eSIM 卡**（例如 9esim V0 eSIM 卡）在 realme UI / ColorOS 上走**系统原生 eSIM 流程**：
在「设置 → 移动网络 → SIM 和 eSIM 卡设置」里直接查看、启用、停用、删除、添加 eSIM 配置文件，不需要第三方 LPA 应用。

本项目从 **v2.1** 起改为 **精简 KernelSU / Magisk 模块 + 轻量 LSPosed 模块（仅作用域勾选「电话服务 `com.android.phone`」）**，加一个控制中心快捷开关小应用：

> **为什么 v2.1 改用 LSPosed 方案？**
> 早期无 Xposed 版本（`v2.0`）直接替换启动类路径里的 `telephony-common.jar` 与 `boot.{art,oat,vdex}`，会导致两个问题：
> 1. 换机型、系统更新或 Google Play ART 更新后必须重新反汇编/编译 60 MB 预编译镜像；
> 2. 在开启 KernelSU / Zygisk Next 卸载模块（umount）时，普通 App 内存里继承的是模块版 `boot.oat`，磁盘上看到的却是原版 `boot.oat`，会触发梆梆壳等加固 App（如中国移动）校验失败闪退。
>
> 改为只 Hook `com.android.phone` 后，`/system/framework/` 与 `boot.oat` 保持 100% 官方原版，彻底消除所有第三方 App 的兼容性与挂载痕迹问题，且跨系统版本通用。（无 Xposed 静态修补的 smali diff 仍保留在 [patches/](patches/) 中供参考。）

## 效果

- 卡槽里的 eSIM 卡被系统识别为可插拔 eUICC，系统自己从卡上读 EID，配置文件列表直接出现在系统设置里。
- 启用 / 停用 / 删除配置文件、改名（名字同步写进卡里），都在原生界面完成。
- 添加 eSIM 使用 Google 的 eSIM 管理程序（EuiccGoogle），完整打通 Android 原生三种安装方式（访问 Google 服务器，需使用境外网络）：
  - **带运营商证书权限（Carrier Privileges）的 App**（如 RedteaGO 等）：在 App 内直接静默下载写入；
  - **普通第三方 App 调用 `EuiccManager`**（如 Firsty、giffgaff 等）：弹出系统级 Google LPA 确认弹窗后后台下载安装；
  - **`LPA:1$...` 链接或系统设置扫码添加**：直接唤起全屏 Google LPA 安装向导页（`QrDownloadActivity`）。
- 指定卡槽插的是**普通 SIM 卡**时，自动回退到原生流程，和没装模块一样。
- eSIM 卡拔出后，设置里不再残留它的配置文件；设置里的 eSIM 总开关随卡的实际状态自动打开 / 关闭。
- 控制中心快捷开关「重新检测 SIM 卡」：热插拔换卡后卡没出来时，点一下给两个卡槽依次断电再上电，不用重启手机。

## 原理

安卓原生只根据卡的 ATR 判断卡槽里是不是 eUICC。实体 eSIM 卡的 ATR 一般不声明 eUICC，系统就会建普通的 `UiccCard`，
LPA 也就没法通过系统发 ES10 指令；而 OPLUS 原本的 eSIM 方案是「卡槽 2 用 GPIO 在实体卡和内置 eSIM 芯片之间切换」，
没有这颗芯片的机型无法使用。本模块的补丁（见 [patches/](patches/)）：

**`telephony-common.jar`**（在启动类路径里）

| 位置 | 改动 |
|---|---|
| `UiccSlot.update(...)` ×2 | 建卡对象前调用 `nesimForceEuicc(slot)`：卡槽号等于 `ro.vendor.oplus.radio.esim.removable_slot` 且有卡时，把它当成 eUICC，系统因此建 `EuiccCard` |
| `UiccSlot.getEid()` | 卡槽 EID 为空（基带不上报）时，返回 `EuiccCard` 自己从卡上读到的 EID；否则 `EuiccCardController` 按 EID 找卡失败，无法切换配置文件 |
| `EuiccCard$1`（读 EID 的回调） | 读 EID 失败或为空 → `UiccSlot.nesimOnEidFailed`：按 ATR 记下这是普通卡，释放卡对象，让 `UiccController` 重新读卡状态，重建时走原生流程 |
| `SubscriptionManagerService` 可用订阅过滤 | 可插拔 eSIM 的订阅只在所属卡（按 EID）插着时才出现，拔卡后不残留 |
| `UiccSlot` / `EuiccCard$1` | 读到 EID 时把 `settings system esim_switch_status` 设为 1，卡拔出或判定为普通卡时设为 0（设置里 eSIM 总开关的状态） |

**`oplus-telephony-common.jar`**

| 位置 | 改动 |
|---|---|
| `OplusUiccManagerImpl.updateSimNameIfNeed` | eUICC 卡槽（或补丁指定的卡槽）上沿用订阅现有的名字，不再改成「SIM2」；原版改名后安卓会把名字写回卡里，覆盖卡上的备注名 |

### 预编译代码

`telephony-common.jar` 在启动类路径里，替换后系统自带的启动镜像会从它开始失效，system_server 的 odex 也会失效，开机明显卡顿。
odrefresh 在 KernelSU 挂载模块之前运行、只能看到原版 jar，没法自动重编。所以模块自带在本机用补丁版 jar 编译的产物，覆盖：

- `/system/framework/arm64/boot.{art,oat,vdex}`、`boot-framework-adservices.*`
- `/system/framework/ocomp/arm64/`（OPLUS 给微信等大应用用的第二个 zygote）
- `/system/framework/oat/arm64/` 里 system_server 类路径各 jar 的 odex / vdex / art

ART 模块（Google Play 系统更新）升级后需要重新编译这些产物，否则会退回卡顿的状态，但不影响开机。

### 其他

- 模块部署 Google 的 eSIM 管理程序 EuiccGoogle 及其特权权限白名单，声明 `android.hardware.telephony.euicc` 特性，设置几个让 ColorOS 显示 eSIM 入口的属性。
- KernelSU 会给普通应用卸载模块挂载，LPA 进程会看不到自己的 APK，所以 `service.sh` 开机后把同一个 APK 装成系统应用的更新（`/data/app`）。
- Google LPA 回报「切换成功」比新配置文件真正加载早，电话应用会把每次切换当成换了新卡、弹「SIM 卡已更改」；`service.sh` 禁用了这个弹窗组件（卸载时恢复）。
- `service.sh` 通过 FRRO（`cmd overlay fabricate`）将电话应用的 `esim_update` 字符串置空，隐藏「SIM 和 eSIM 卡设置」里「SIM 卡」栏右上角无用的「更新」按钮（卸载时移除）。
- 防卡开机：连续两次开机没完成，第三次开机自动不加载本模块。也可以开机时连按音量下键进 KernelSU 安全模式。

## 目录

```
esim-hook/         LSPosed Hook 模块源码（仅作用于 com.android.phone，Java + build.sh 构建）
module/            精简 KernelSU / Magisk 模块脚本和配置（不含二进制，见下）
patches/           旧版无 Xposed 静态修补框架 smali 的改动参考（diff）
simredetect/       控制中心快捷开关应用的源码（smali + 资源，apktool 构建）
tools/             构建辅助脚本
docs/BUILD.md      旧版无 Xposed 静态修补方案的构建步骤
```

**仓库里不包含任何专有二进制文件**：Google 的 `EuiccGoogle.apk` 属于 Google 专有代码，不能以 GPL 发布，需要自行放入 `module/system/system_ext/priv-app/EuiccGoogle/EuiccGoogle.apk` 并构建 `esim-hook/` 与 `simredetect/` 后打包。

## 使用

1. 在 KernelSU / Magisk 里刷入模块 zip（或在 Releases 下载），重启后 `service.sh` 会自动安装「原生可插拔 eSIM Hook」和「SIM 卡重新检测」。
2. 打开 **LSPosed 管理器 → 模块 →「原生可插拔 eSIM Hook」**，启用开关并确认作用域仅勾选 **「电话服务（`com.android.phone`）」**，重启一次生效。
3. 把实体 eSIM 卡插进卡 2（卡槽号可在 `system.prop` 的 `ro.vendor.oplus.radio.esim.removable_slot` 改：0 = 卡 1，1 = 卡 2，-1 = 关闭补丁）。
4. 打开「设置 → 移动网络 → SIM 和 eSIM 卡设置」。
5. （可选）在控制中心编辑页添加「重新检测 SIM 卡」，并在 KernelSU → 超级用户里给「SIM 卡重新检测」开 root 授权。

卸载：在 KernelSU 里卸载模块并重启，`uninstall.sh` 会移除 LPA、快捷开关应用、LSPosed Hook 应用以及 FRRO，恢复被禁用的弹窗和相关设置。

## 已知限制

- 只适配上面那一个系统版本；换版本要重新制作。
- 添加 eSIM 依赖 Google 服务器，国内网络下不可用。
- 「重置 eSIM」会清空卡上全部配置文件。
- 「普通卡」的判定只保存在电话进程内存里，每次开机重新判断；一张真正的 eSIM 卡如果开机时恰好读 EID 失败，会被当成普通卡直到下次开机。

## 致谢

思路参考了「ColorOS eSIM Lite」模块（作者 星坠青川）和 PseudoEuicc（LSPosed 模块），
本项目改为直接修补框架、走原生 `EuiccCard` 流程，不依赖 Xposed。

## 许可

[GPL-3.0](LICENSE)。仅适用于本仓库中的原创内容（脚本、补丁、快捷开关应用源码、文档）；
补丁所修改的系统框架以及 EuiccGoogle 等组件的版权归其各自所有者。
