# agent-usage-macos-floating-widgets

[English](README.md)

两个 macOS 桌面小组件，大小和系统 widget 一样，放在桌面上、在所有窗口下面。

| Usage | Audio Switcher |
|---|---|
| ![Usage](docs/usage.png) | ![Audio Switcher](docs/audio-switcher.png) |
| 你的 Claude 和 Codex 订阅，7 天额度用了多少、多久后重置。 | 点一下，同时切换声音输出和麦克风。每一行是一种组合：左边是声音从哪出，右边是用哪个麦克风。 |

**为什么做。** 想看 Claude Code 和 Codex 的每周用量，得打开一个会话或设置页面；macOS 换音箱和麦克风要点好几下，蓝牙设备有时还得重连。这两个小组件让你看一眼、点一下就行。

## 怎么装

这个 repo 是写给你的 coding agent 看的。把它 clone 到一个会一直保留的位置（以后修改和卸载都要从这里运行），用 Claude Code、Codex 或类似的 agent 打开它，然后说：

> 读一下 AGENT-SETUP.md，帮我把这两个小组件装好。

agent 会先问你要哪几个小组件，再查你的 Mac 上它们需要的东西，然后用你的语言一次问一个问题，把答案写进 config 文件，然后 build、安装并自检你选的小组件。

**需要：** macOS 14 以上，以及 Xcode Command Line Tools 里的 Swift 5.10 或更新版本（只装 Audio Switcher 的话 macOS 13 也行），要 Claude 那一条的话还需要 `jq`（macOS 15 自带，13/14 用 Homebrew 装）。Usage 需要 Claude 订阅（比如 Pro 或 Max）和/或 Codex CLI，这些服务不是每个地区都提供，请先确认你所在的地区能用。Audio Switcher 不需要任何订阅，它通过 Homebrew 装的 [`blueutil`](https://github.com/toy/blueutil) 连接蓝牙设备（下载慢的话可以用 Homebrew 镜像）。两个小组件可以只装其中一个。小组件界面上的文字和提示是英文的。

## 安装会改动你 Mac 上的什么

- 在 `/Applications` 里加上 `Usage.app` 和/或 `Audio Switcher.app`；你同意的话，再加到开机启动（Open at Login）。
- 如果要 Claude 那一条：把 Claude Code 的 status line（`~/.claude/settings.json` 里的 `statusLine`）指向 `~/.claude/usage-widget/` 里的一个小 hook。你原来的 status line 会在它之后照常运行，`settings.json` 会先备份一份 `settings.json.before-usage`。Claude Code 的功能不受影响：hook 自己不显示任何内容，在我们的测试机上，每次刷新 status line 平均多花约 30 毫秒。如果你原来没有 status line，底部有些提示（比如 `? for shortcuts`）会不再显示，因为只要设置了 status line，Claude Code 就会隐藏它们。如果你以后换了 status line（比如用 `/statusline`），Claude 那一条会停止更新，重新运行 `usage/scripts/install-statusline.sh` 即可恢复。
- 可能用 Homebrew 装 `jq` 和 `blueutil`。

想全部撤销，让你的 agent 照 [AGENT-SETUP.md](AGENT-SETUP.md) 里的 "Removing everything" 做。

## 要改什么，去哪个文件

| 想改的 | 文件 |
|---|---|
| 声音设备和每一行的组合 | `audio-switcher/Config.swift` |
| 显示哪几条、只看哪个 Claude 账号、夜间不刷新的时段 | `usage/app/Sources/Usage/Config.swift` |
| App 的 identifier | `audio-switcher/Info.plist`、`usage/Info.plist` |
| Claude 用量是怎么记录下来的 | `usage/statusline/usage-statusline.sh`，由 `usage/scripts/install-statusline.sh` 安装 |
| 为什么这样设计 | `docs/design.zh-CN.md` |
| 做 Mac 小浮窗容易踩的坑 | `skills/macos-floating-widget/SKILL.md` |

## 隐私

- **小组件本身不联网**，也不需要 API key。Usage 只读本地文件：status line hook 写的快照（`~/.claude/usage-widget/usage-snapshot.json`）、Codex 自己的会话记录（`~/.codex/sessions`），以及 Claude 和 ChatGPT app 里的菜单栏图标。
- **Status line hook** 会从 `~/.claude.json` 读你的 Claude 账号邮箱，把 `@` 前面的部分存进快照，用来区分账号。它还会在旁边给每个 Claude Code 会话存一个小文件（文件名是会话 id，内容是这个会话的 API 累计用时和最近一次的用量数字），用来分辨新回复和旧数字。
- **安装过程由你的 coding agent 完成。** 它会读取你的声音设备、蓝牙地址和 Claude Code 设置，如果你的 agent 在云端运行，这些内容会被它所用的服务看到。
- **有四个文件会存着你的信息：** 两个 `Config.swift`（设备名、蓝牙地址，可能还有 Claude 账号名）和两个 `Info.plist`（你的 id）。这份留在本地，不要 push 到公开的 fork。

## 支持

本项目与 Anthropic、OpenAI 没有关联。Usage 读取的是 Claude Code 和 Codex CLI 为自己写下的文件，它们更新后某一条可能暂时读不出来，要等这个 repo 跟上。

按现状提供。欢迎提 issue，但不保证都会回复。提 issue 时请不要贴你自己的设备名、蓝牙地址和会话记录。

## License

MIT
