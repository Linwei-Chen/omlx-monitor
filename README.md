# oMLX Monitor

在 macOS 菜单栏看 oMLX 所有活跃请求的 **Prefill（读入）与 Decode（出字）合计速度**。可同时查看实时和平均值，单位为 tok/s。它是独立的社区应用，使用 oMLX 的只读活动接口。

## 安装

1. 在 Apple Silicon Mac 上，从 [GitHub Releases](https://github.com/Linwei-Chen/omlx-monitor/releases/latest) 下载 ZIP。
2. 解压，把 **oMLX Monitor.app** 拖入「应用程序」，双击打开。读数位于顶部菜单栏。点击读数进入「菜单栏显示设置…」。
3. 发行包使用本地签名，未经 Apple 公证。如果系统拦截，核对下载来源后，可在「系统设置 → 隐私与安全性」允许打开，或按下文从源码构建。

支持 macOS 13 及以上。已验证 oMLX 0.8.5.dev1，包括通过 oMLX 启动的 Splash。默认从当前用户的 `~/.omlx/settings.json` 读取端口及认证设置，访问回环地址上的 `/admin/api/activity`。退出监控器后，原有推理服务继续工作。

## 用 SSH 转发监控另一台 Mac

先将运行 oMLX 的 Mac 的服务端口转发到本机回环地址。点击菜单栏 → **连接与管理密钥…**，填入转发的本机端口和远端 oMLX 管理密钥，点击 **验证并保存**。验证使用只读活动接口。验证失败时保留原设置。

独立端口和密钥保存在本机钥匙串。独立模式只连接指定的回环端口，认证失败时会提示错误。请为隧道保留专用监听端口。选择 **清除独立密钥，使用本机配置** 可切回默认模式。监控器不会写入 oMLX 配置文件。

也支持用管道将密钥交给安装包中的 `OMLXMonitor --set-monitor-key-stdin <本机端口>`。密钥只从标准输入读取，命令参数中只需指定端口。

## 显示与统计

- 八种固定宽度模板包括纯数字双行、P/D 双行、详细双行、P/D 单行、仅 Prefill、仅 Decode、仅图标，以及实时和平均双列。可调整顺序、单位、小数位、实／均标识及空闲显示。
- 约每秒采样一次，按请求汇总各模型的进度增量，以最近约三秒平滑实时读数。首次观察用引擎给出的速度作为起点。
- 平均值按该阶段活跃的经过时间加权。四路一起生成一秒，分母计约一秒。空闲和断线时间跳过，完全落在两次采样之间的短请求可能漏记。菜单中可清除本次平均值。
- 从旧版「oMLX 速度」升级时，已有偏好和菜单栏顺序会延续。首次安装时，如同机装有 Inferd Control，可沿用它的显示配置。

## 从源码构建

需要 Xcode Command Line Tools 或 Xcode（Swift 5.9 或更新版本）。

```sh
git clone https://github.com/Linwei-Chen/omlx-monitor.git
cd omlx-monitor
./build.sh
./test.sh
open "build/oMLX Monitor.app"
```

要检查本机接口，可在构建后运行 `"build/oMLX Monitor.app/Contents/MacOS/OMLXMonitor" --check`，读取四次活动快照。

## 许可证

采用 [Apache License 2.0](LICENSE)。菜单栏模板和排版改编自 [Inferd Control](https://github.com/Linwei-Chen/inferd-control)。归属说明见 [NOTICE](NOTICE)。
