# 静笺个人签名与安装

Mac mini 运行独立的用户 LaunchAgent。构建目录、状态文件和签名检查均与 Health Tracker 分开。设备与 Team 信息放在当前用户的 Application Support 目录，不写入工程。续签程序不读取 Apple ID 密码，也不将项目上传到任何代码托管平台。

每 30 分钟检查一次主应用、短信扩展、电话扩展中最早的过期时间，剩余不足 72 小时或本机项目源码变化时重新构建。只归档这三个应用标识临近到期的本地描述文件。安装前验证包标识、设备、签名、两个钥匙串组的权限隔离、两个扩展入口、短信模型和内置号码库。使用原标识覆盖安装，手机暂时不在线时保留签名产物，下次重试。正常检查不会反复安装。

在 Mac mini 的项目目录查看状态、触发检查或停用任务。

```sh
/usr/bin/python3 Tools/renew.py status
launchctl kickstart gui/$(id -u)/com.longfeihao.quietsms.renew
# 如要停用
launchctl bootout gui/$(id -u)/com.longfeihao.quietsms.renew
```

状态与日志保存在 `~/Library/Application Support/QuietSMSSigner/`。如需迁移，在新主机完成 Xcode 登录、信任及无线配对，再设置环境变量 IOS_DEVICE_ID 和 DEVELOPMENT_TEAM，运行 `/usr/bin/python3 Tools/renew.py setup`。

续签依赖手机与 Mac mini 在可互访的网络、开发者模式、有效 Xcode 登录和系统认可的签名身份。免费描述文件只有 7 天有效，离线时间过长会影响过滤功能。代码变更需手动同步到 Mac mini，不会自动从网络更新。切勿把私钥、描述文件、设备配置、签名产物或安装回执上传到公共仓库。

## 0.4.1（41）检查

2026-12-29 已在 iPhone 上覆盖安装，回读为 0.4.1（41）。签名包的主应用和两个扩展构建号一致。检查两个专属钥匙串组、内置号码库与短信模型摘要均通过，续签任务复查正常。0.4.1 沿用 0.4.0 的短信与电话配置格式。

本次验证包括 30 项核心测试、10 项模拟器集成测试和 8 条界面流程，均通过。独立设置流程还在 iPhone SE 第三代模拟器的深色模式和加大两档的字号下通过。系统切换器、真实来电和运营商收信未在个人设备上触发。部分测试结束后 Xcode 自动采集模拟器诊断时未找到 simctl，测试结果和截图已正常收集。
