# 81 Desk

放在 Mac 桌面角落的 Oscar Piastri 非官方车迷桌宠。平时安静地待着，点一下才说一句。可以自己做衣服、表情和发饰。

[下载安装包](https://github.com/ZnonYmitY/81-desk/releases/latest) · [下载左侧考拉示例包](https://github.com/ZnonYmitY/81-desk/releases/latest/download/koala-left.zip) · [投稿指南](CONTRIBUTING.md) · [Piasnews](https://znonymity.github.io/piasnews/)

![点按时的三个气泡搭配示例](docs/pairings.png)

## 开始使用

适用于 **Apple 芯片 Mac，macOS 13 及以上**。从 Releases 下载 DMG，把应用拖入 Applications 后打开。测试版使用临时签名，未经 Apple 公证，系统可能阻止运行。也可以审阅源码后在本机编译。

- **点人物**出现一句，再点换一句。点气泡右上角 × 收起，正文上方没有标签，右键气泡或点菜单栏 81 的「关于这句话」查看类别和出处。点击新闻和原话正文也能打开来源。后台刷新不会打断阅读。
- **按住拖动**调整位置。拖动、换装、改变大小以后，下次点人物可能有相应吐槽。
- **点衣服图标**试穿。先在左侧看效果，保存后更新桌面搭配。取消或关窗会保留原来的搭配。
- **点菜单栏 81** 或右键人物切换内容和大小，隐藏、恢复或退出。鼠标穿透开启时从菜单栏关闭。

![试衣间实际应用截图](docs/fitting.png)

## 让表情跟着这句话

第一次打开默认选「对视」。从旧版升级会保留原来选好的表情、服装和发饰。

![从左到右为偷笑、微笑、淡定、对视](docs/expressions.png)

**表情跟随气泡**默认开启。点出一句话时显示相应的静态表情，收起后恢复保存的搭配。比如「这就是我兴奋的表情」配淡定，赛程提醒配对视，前三名的正式赛果配微笑。都是车迷选的配图。没有定时换脸，也不会自动播放人物动画。

要一直看向你，打开试衣间，选择「对视」，取消勾选「表情跟随气泡」，再点「保存搭配」。也能从菜单栏 81 随时切换。自定义对照关系见[投稿指南](CONTRIBUTING.md#给一句话配表情)。

## 添加一件自己的作品

1. 解压[示例包](https://github.com/ZnonYmitY/81-desk/releases/latest/download/koala-left.zip)。在试衣间点「素材文件夹」，将整个 `koala-left` 文件夹放进去。
2. 回到试衣间点「刷新素材」。在「发饰」选择「左侧考拉」，点「保存搭配」。移走文件夹后再次刷新即可移除。
3. 做好自己的静态 PNG 和 `pack.json`，按[投稿指南](CONTRIBUTING.md)试穿并提交 Pull Request。通过审核的素材可随下一次应用发行版提供。应用不会自动下载社区文件。

## 气泡和数据

| 内容 | 维护方式 |
| --- | --- |
| [经典原话](Content/quotes.json) | 原文、中文译文、语境和出处。省略号表示删节。 |
| [新闻转述](Content/news.json) | 用第一人称转述可核实的报道，保留来源和日期，不代表本人发言。无法确定说话人的标题保留原题。 |
| [原创演绎](Content/asides.json) | 预写的车迷创作，按本地时间、桌宠操作或关联故事筛选。 |

启动时和每 15 分钟从 Piasnews 的公开网址读取热榜、赛历和赛果。新闻最长显示 72 小时，正式赛果 24 小时。赛程按北京时间标注。过期气泡会收起。应用没有录音、键盘监控、聊天模型或登录要求。偏好和自定义素材保存在本机。更多操作见[使用说明](README.txt)。

## 本机构建

在装有 Swift 编译器和 Xcode Command Line Tools 的 Apple 芯片 Mac 上，进入仓库目录运行以下命令。Node.js 20+ 仅供语料和素材检查使用。

```sh
node --test Tests/*.mjs
bash build.sh --app
open "dist/81 Desk.app"
```

运行 `bash build.sh` 可生成 DMG、示例 ZIP 和 SHA256SUMS。构建时会校验临时签名、渲染静态预览并执行窗口交互测试。可单独检查真实数据连接和本地示例包。

```sh
"dist/81 Desk.app/Contents/MacOS/Desk81" --verify --live --packs "$PWD/Examples" "$PWD/dist"
```

独立车迷作品，与本人、车队和赛事官方无关联。内置形象均为[静态 AI 作品](docs/artwork.md)，未包含采访视频、录音或真人动态素材。
