<a href="https://delermanboy.github.io/gut-city/"><img width="100%" src="gallery/reel/cover.jpg" alt="菌邻城下"></a>

<p align="center"><a href="https://delermanboy.github.io/gut-city/"><img width="32.8%" src="gallery/reel/open.svg" alt="进入游戏展页"></a><a href="https://delermanboy.github.io/gut-city/reel/#demo"><img width="32.8%" src="gallery/reel/play.svg" alt="场景切换"></a><a href="https://delermanboy.github.io/delermanboy/watch/gut-city/"><img width="32.8%" src="gallery/reel/watch.svg" alt="预告 00:27"></a></p>

**开发中　·　Godot 4.7**　 [下载 Windows x64 试玩版](https://github.com/delermanboy/gut-city/releases/download/v0.1.0-preview/GutCity-Windows-x64.zip)　 ·　 [版本说明与校验值](https://github.com/delermanboy/gut-city/releases/tag/v0.1.0-preview)

你是丁丁，一株住在肠道里的丁酸菌。城里下起了油雨，手里只有三张食物牌。先投哪一张，才能让城里的灯继续亮着？

## 油雨落下之前

<a href="https://delermanboy.github.io/gut-city/reel/#demo"><img width="100%" src="gallery/reel/interaction.gif" alt="油雨落下之前"></a>

[切换三幕游戏原画 ↗](https://delermanboy.github.io/gut-city/reel/#demo)　 ·　灯火、油雨与洪水，同一座菌城的三个时刻。

## 一夜的选择

<a href="https://delermanboy.github.io/gut-city/reel/#film"><img width="100%" src="gallery/reel/live.gif" alt="微城亮灯 · 油雨与配餐 · 城防与重建"></a>

[播放 27 秒宣传片 ↗](https://delermanboy.github.io/gut-city/reel/#film)　 ·　 [下载原片](gallery/gut-city.mp4)

## 第一次进城

下载后解压，运行 `GutCity-Windows-x64.exe`。在标题页选择 **体验**，用约三分钟玩一段「油雨一夜」。点按鼠标或空格推进对话，遇到分支时点选答案。到了配餐台，选择食物牌，观察每回合的产出和城市变化。

| 夜市里的选择 | 配餐台 |
| :---: | :---: |
| ![夜市剧情分支](gallery/choice.png) | ![三张食物牌与回合结算](gallery/meal.png) |

主线剧情从 **开始** 进入。第一章「油雨」围绕配餐展开，第二章「城墙与巡逻队」要把有限的材料分给三座桥，第三章「洪水」则要在冲击过后重建菌城。标题页的 **菌群构筑** 还可以单独试玩。

<details>
<summary>展开查看标题画面、序章与菌群构筑实机截图</summary>

![标题页](gallery/title.png)

| 序章 | 菌群构筑 |
| :---: | :---: |
| ![夜晚的书桌](gallery/story.png) | ![菌群构筑的手牌与回合](gallery/colony.png) |

</details>

## 从源码运行

使用 Godot 4.7.2 标准版打开根目录的 [project.godot](project.godot)。等待首次资源导入完成，按 F5 启动。仓库包含运行所需的美术、字体、环境声和脚本。首次导入期间如果出现字体缓存提示，请等导入完成后重新打开项目。

也可以在仓库根目录运行以下命令。

~~~sh
godot --headless --path . --import
godot --path .
~~~

- [章节与分支](data/chapter1.json) · [对话系统](scripts/dialogue) · [玩法逻辑](scripts/gameplay) · [场景](scenes)
- 本次修复了菌群构筑页的返回按钮，简化了配餐台的文字描边。部分界面的点击范围与章节衔接尚未全面验证。
- 这是开发中的科普作品。游戏数值和结局为叙事设计，不构成医疗建议。

## 制作与素材

炎途有光 studio · [制作名单](data/credits.json) · [声音说明](data/credits.txt) · [字体许可](assets/fonts/OFL.txt)

本仓库公开的是开发快照。游戏剧情、角色、美术和音频的权利归各自权利人所有。

---

<sub>[作品放映室](https://delermanboy.github.io/delermanboy/)　 /　 [全部 14 部短片](https://delermanboy.github.io/delermanboy/#works)　 ·　 接着看　[南医大江宁校区 ↗](https://delermanboy.github.io/delermanboy/watch/nmu/)</sub>
