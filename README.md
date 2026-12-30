# G*Power 简体中文 · macOS

**[下载安装器（ZIP）](https://github.com/Luminous616/gpower-zh-macos/releases/latest/download/GPower-ZH-macOS.zip)**　·　[发布记录与校验值](https://github.com/Luminous616/gpower-zh-macos/releases/latest)　·　[反馈翻译问题](https://github.com/Luminous616/gpower-zh-macos/issues)

这是一个非官方的 G*Power 汉化工具，仅支持 macOS 12 及以上版本。安装器在你的 Mac 上生成独立的中文版，保留英文原版。无需终端、管理员权限或开发工具。

## 一键安装

1. 下载并解压 `GPower-ZH-macOS.zip`，双击 **GPower 中文安装器**。
2. 阅读 [G*Power 官网使用条款](https://www.psychologie.hhu.de/arbeitsgruppen/allgemeine-psychologie-und-arbeitspsychologie/gpower)，同意后点 **一键安装**。安装器会从德国杜塞尔多夫大学（HHU）官网下载原版 3.1.9.7，验证文件后在本机完成汉化。
3. 安装完成后会自动打开中文版。以后可以用 Spotlight 搜索 **GPower 中文版**，也可以在访达按 ⇧⌘G，输入 `~/Applications` 打开个人应用程序文件夹。

**首次打开**　安装器仅做了本地签名，未经 Apple 公证。如果 macOS 提示无法验证开发者，请先核对下载来源和发布页的 SHA-256。确认可信后，按 [Apple 的说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac) 在「系统设置 → 隐私与安全性」中单独允许打开该应用。

**已有原版**　点 **选择本地原版…**，选中解压后的 `G*Power.app`，再点 **一键安装**。只支持下列官方版本。

| G*Power 版本 | 安装方式 | 处理器 |
| --- | --- | --- |
| 3.1.9.7 | 官网自动下载或选择本地原版 | Apple 芯片、Intel |
| 3.1.9.6 | 选择本地原版 | Intel，Apple 芯片需 Rosetta |

**更新与卸载**　安装器不会覆盖同名应用。已安装本工具的 3.1.9.6 中文版时，新版会另存为 `GPower 中文版 3.1.9.7.app`。如需重装同一版本，请先退出并移走旧副本。卸载时将生成的中文版移到废纸篓即可。

## 中文界面

已汉化检验族、统计检验、功效分析类型、输入与输出参数、效应量估算、分析记录和图表等。部分少见提示可能仍显示英文。下图截自 3.1.9.6 中文版。

<img src="docs/main.png" width="590" alt="独立样本双尾 t 检验，估算总样本量 210">

<details>
<summary>查看中文功效曲线</summary>

<img src="docs/plot.png" width="720" alt="横轴为统计功效，纵轴为总样本量的功效曲线">

</details>

**Logistic 回归灵敏度分析**　计算前请按研究假设手动选择 `p2 <= p1` 或 `p2 >= p1`。测试时观察到进入此界面的初始方向有时不同，原因尚未确定。分别指定两个方向后，中英文对应结果均一致。

## 验证与开发

安装器校验官网压缩包的 SHA-256、原版应用签名和版本。在副本中修改界面资源、文字和加载配置，加入中文界面组件，并在本机重新签名。安装前后校验各架构的 `__text` 机器码段。遇到未知版本或校验不通过时会停止安装。

回归测试使用同一版本分别构建英文、中文测试副本，按相同输入比较两边显示的结果。测试覆盖 5 个检验族、49 种检验的 241 种界面组合，其中 49 组默认计算和 4 组补充计算共核对 283 个数值，另核对 50 条分析记录。测试会单独打印 Logistic 回归初始方向，再固定输入做对照。测试环境为 Apple 芯片 Mac，x86_64 通过 Rosetta 运行，尚未在 Intel 实机上验证。

开发需要 Xcode 命令行工具，运行界面对照测试还需要 Python 3 和图形登录会话。请先阅读并接受官网使用条款。

```bash
./build.sh
./tests/install.sh
./tests/run.sh "$HOME/Downloads/G*Power.app"
```

- `dist/` 包含安装器 ZIP 和 `SHA256SUMS`。安装测试默认从官网下载，可给脚本传入本地原版路径。
- `zh-Hans/Localizable.json` 为翻译词典。提交问题时请附上 G*Power 版本、检验名称、英文原词和建议译法，截图请隐去个人数据。
- `GP_ARCH=x86_64` 可指定测试架构，`GP_QA_DIR` 可指定保存测试截图和日志的目录。

## 许可与致谢

本项目原创代码按 [MIT 许可](LICENSE) 开放。G*Power 软件、原始界面文字、图标和截图中的第三方内容仍归各自权利人所有。仓库和安装器均不包含 G*Power 原程序。使用、引用和再分发原软件请遵循 [HHU 官方说明](https://www.psychologie.hhu.de/arbeitsgruppen/allgemeine-psychologie-und-arbeitspsychologie/gpower)。请分享本项目链接，避免直接分发生成的应用副本。
