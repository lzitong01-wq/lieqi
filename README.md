# 列棋（v4.3.0）

像素风黑白棋 + 三幕剧情。依据《黑白棋改 (1)》《20261204改》、6 个 CSV 对话文件、4 首 BGM 与两张像素素材制作。本版把游戏名定为 **列棋**，接入金币 P1 奖章、蘑菇大王 P2 像素立绘与 16×16 ICO 桌面图标/封面，并按 BGM 的 A/D 小调、温暖原声风格重做了整套音效。

- **剧情**：6 个 CSV（0000–0005），逐字播放 + 立绘高亮 + 对话框小尖尖 + 1 秒黑屏转场
- **玩法**：黑白棋部署、小动物、道具、净化之气商店、进度条、45 秒计时、提示、三档 AI、蘑菇大王 Boss
- **音频**：4 首 BGM（序章/启程/对局/真相）+ 18 个音效（7 个真实录音转 WAV + 9 个补充合成 + 2 个金币原样 MP3）
- **图标**：手机桌面 / 启动封面 / 菜单封面均为 16×16 ICO「精灵-0001」
- **金币动画**：净化获得金币时，从产生格生成 P1 金币并飞向顶部货币槽
- **界面**：顶部预留前置摄像头安全区；对局状态卡填补留白
- **Boss**：蘑菇大王立绘改为 P2（16×21 像素 sprite，最近邻放大）
- **安装包**：`build/列棋.apk`　**源码包**：`build/列棋_源码_v4.3.0.zip`

![界面总览](docs/screenshots/00_contact_sheet.png)

## 一、交付物

| 项 | 值 |
|---|---|
| APK | `build/列棋.apk`（导出产物，不进仓库） |
| 源码 ZIP | `build/列棋_源码_v4.3.0.zip`（导出产物，不进仓库） |
| 大小 / SHA256 | 40,409,360 字节（38.54 MB） / `606F8FDD261B1B8A2DD66A704322AFAB3445EE5513242F446246D0E26741660B` |
| 应用名 / 包名 | **列棋** / `com.dsh.reversi`（包名沿用，可直接覆盖安装） |
| 版本 | versionCode **10** · versionName **4.3.0** |
| SDK / 架构 / 方向 | minSdk 24 · targetSdk 36 / arm64-v8a / portrait |
| 签名 | debug keystore，`apksigner verify` 通过（v2 + v3） |
| 权限 | `android.permission.VIBRATE` |
| 手机桌面图标 | 16×16 ICO「精灵-0001」最近邻放大：自适应图标 + 192px 旧版图标 |
| 启动 / 菜单封面 | 同一 ICO：`splash.png` 启动闪现、菜单封面、关于页图 |
| 工程 | 本仓库根目录（含 `project.godot`，Godot 4.6.3 可直接打开） |
| 截图 | `docs/screenshots/`（22 张界面 + 3 张布局图 + 拼图） |

![主菜单](docs/screenshots/01_menu.png)
![启动封面](assets/art/cover/splash.png)

## 二、六段 CSV 剧情与流程

`assets/dialogues/0000.csv – 0005.csv` 为 GBK 原文的 UTF-8 副本，列结构不变：

```
TEXTID,TEXT,NEXTTEXTID,AFFILIATUION
```

- `TEXTID`：文本 id；程序按 id 读取
- `NEXTTEXTID`：下一句 id，`0` 表示本段结束
- `AFFILIATUION`：0 村民 / 1 玩家 / 2 第二关的怪 / 3 蘑菇大王 / 4 旁白

本次文件与“每关前 / 每关后”对应：

| CSV | 内容 | 用途 |
|---|---|---|
| 0000 | 外乡人，救救我们！村子被黑色侵蚀包围了 | 第一幕关卡前（最后一句由玩家说出） |
| 0001 | 太感谢你了！……都是因为野外的蘑菇大王 | 第一幕关卡后 |
| 0002 | 站住！你就是那个入侵的蘑菇大王？ | 第二幕关卡前 |
| 0003 | 吼……你等着！大王不会放过你的 | 第二幕关卡后 |
| 0004 | 看来你就是蘑菇大王？（Boss 揭秘） | 第三幕关卡前 |
| 0005 | 终于打败了蘑菇大王……一本笔记 | 第三幕关卡后（尾声） |

**游戏流程**：

```
0000 → 第一幕 8×8（简单 + 教程）
     → 0001（后）→ 黑屏 1s → 0002（前）→ 难度 → 第二幕 10×10
     → 0003（后）→ 黑屏 1s → 0004（前）→ 难度 → 第三幕 10×10 Boss
     → 0005 → “旅途已经结束”：再次踏上旅途 / 退出游戏
```

- 每幕战斗前的对话结束进入难度选择（第一幕除外，固定简单）。
- 对话结束进入战斗前存档；每关通关后再存档；主菜单“继续”按 `story_stage / story_phase` 回到对应对话或关卡。
- 对话：10 字/秒逐字播放；播放中点击补全，再点下一句；播完 5 秒未点击自动下一句。

![第一幕](docs/screenshots/02_story_act1.png)
![蘑菇大王 P2](docs/screenshots/04_story_act3.png)

## 三、本版新增 / 修改

### 1. 长按道具 / 小动物查看效果

- 战斗中长按底部道具/小动物图标，弹出缩小版对话框，只显示**使用效果**，不显示名称、价格。
- 长按期间关卡**倒计时不暂停**；松手关闭；气泡带小尖尖指向图标。

![长按查看效果](docs/screenshots/07b_longpress.png)

### 2. 对话小尖尖

- 对话框顶部三角形小尖尖：NPC 说话指左，玩家说话指右，旁白默认指右；带描边，在深色背景上可见。

### 3. 弹窗关闭

- 通用弹窗、商店购买/详情/替换弹窗：**点击弹窗之外直接关闭**。
- “重新开始？”弹窗右上角 **×**；按钮为“重新开始 / 切换难度”；“切换难度”进入难度选择并重新开始。

![重新开始弹窗](docs/screenshots/09b_restart.png)

### 4. 炸弹可以放在空格

- 炸弹可放在**没有任何单位的空格**，清除自身及周围 8 格单位/蘑菇；目标高亮覆盖全棋盘；炸弹仍会被消耗；圣光会被炸掉。

### 5. 一次购买多个

- 修复购买弹窗数量闭包只按 1 个结算的问题：`+ / -` 的数量真正传给 `buy_item / buy_animal`。
- 一次购买 N 个：数量 +N、货币扣 N 份；购买上限按“当前货币 / 单价”计算并显示。

![一次购买多个](docs/screenshots/08b_purchase.png)

### 6. 黑屏 1 秒

- 在关卡后对话结束时播放 1 秒黑屏，把本关后对话与下一关前对话分开：`0001 → 黑屏 → 0002`、`0003 → 黑屏 → 0004`。
- 0.15s 淡入 + 0.7s 保持 + 0.15s 淡出；黑屏期间阻止点击。

### 7. 提示同轮只生效一次

- 同一轮次第一次点提示正常扣次数并给出结果；之后再点不扣次数、不改结果，光圈保持原落点，并提示“本轮提示已生效，结果不会改变”。
- 进入下一轮后重置。

### 8. BGM 替换

4 首 MP3 已转为 OGG、循环播放，`Audio` 自动交叉淡入淡出：

| 文件 | 使用的场景 |
|---|---|
| `1序章，平和的村子` → `bgm_peace.ogg` | 主菜单、设置/关于/规则、第一幕剧情、难度 1 |
| `2启程` → `bgm_depart.ogg` | 第二幕剧情（0001+0002）、难度 2 |
| `对局中bgm` → `bgm_battle.ogg` | 所有战斗关卡（含 Boss 战、教程） |
| `4真实的村子？` → `bgm_truth.ogg` | 第三幕剧情（0003+0004）、尾声（0005）、难度 3 |

### 9. 音效：真实录音 + 补充合成（v4.2.1）

本版把主要动作音效换成提供的 7 个真实录音，按文件名映射；其余补充音效保留合成版：

| 游戏内 key | 提供的文件 | 用途 | 来源 / 许可 |
|---|---|---|---|
| `click` | click_button.mp3 | 按钮 / 关闭弹窗 | Mixkit #2568，Mixkit Free License（免署名） |
| `dialog` | click_dialog.mp3 | 点击对话框 / 对话翻页 | Mixkit #1125，Mixkit Free License（免署名） |
| `warn` | countdown_7s.mp3 | 剩余 7 秒倒计时（7.0s） | SoundBible "Ticking Clock" by KevanGC，Public Domain（免署名） |
| `place` | place_piece.mp3 | 落子 | Mixkit #2070，Mixkit Free License（免署名） |
| `flip` | flip_piece.mp3 | 翻转棋子 | Mixkit #216，Mixkit Free License（免署名） |
| `crush` | stone_crush.mp3 | 锤子敲碎单位 / 石头崩解 | SoundBible "Crumbling" by Mike Koenig，**CC-BY 3.0（必须署名）** |
| `bomb` | bomb_boom.mp3 | 炸弹爆炸 | SoundBible "Blast" by SoundBible.com，**CC-BY 3.0（必须署名）** |

- 每个 MP3 转为 44.1 kHz / 16-bit 单声道 WAV；文件内容未做音量/均衡/降噪处理。
- 播放时用 `SFX_GAIN_DB` 做混音增益（不修改源文件）：`place -4dB`、`flip -5dB`、`bomb -3dB`、`dialog +3dB`，其余 0。
- 7 秒倒计时使用专用播放器，回合结束/进入商店/对局结束时立即停止，避免跨回合拖尾。
- 其余 9 个补充音效仍由 `tools/gen_sfx_v2.py` 生成：`tick`（非法点击）、`hint`（提示）、`item`（圣盾/圣光/风车）、`special`（狐狸/蘑菇/破盾）、`win`、`lose`、`blackout`（黑屏）、`coin`（合成金币音，现已被真实金币音效替代，保留备用）、`error`（购买失败）。
- 另有 2 个用户提供的原样 MP3 金币音效：`coin_clink.mp3`（真实金币碰撞，对局获得金币时与飞行动画同步）、`coin_game_touch.mp3`（电子提示音，商店购买成功时）。均按位原样交付，未转码、未调音量，Mixkit Free License 免署名。
- 峰值/RMS 清单：`assets/audio/manifest.json`；原始文件与许可证：`tools/audio_source/`、`docs/audio_licenses.txt`。

### 10. 音效来源与许可（07 个真实录音）

**必须保留的 CC-BY 3.0 署名**：

```
音效 "Crumbling" by Mike Koenig, "Blast" by SoundBible.com
—— https://soundbible.com ，CC BY 3.0

Sound effects "Crumbling" by Mike Koenig and "Blast" by SoundBible.com
from https://soundbible.com, licensed under CC BY 3.0.
```

其余 5 个为免署名素材：Mixkit Free License（click_button、click_dialog、place_piece、flip_piece）与 Public Domain（countdown_7s，作者 KevanGC）。完整来源、直链、作者与许可原文见 `docs/audio_licenses.txt`；随包分发的许可与署名见 `assets/audio/LICENSES.txt`，字体与引擎许可全文见 `LICENSES/`。

### 11. 金币飞行动画 / 顶部安全区 / P2 Boss（v4.3）

- **金币来源动画**：净化获得 N 个金币时，从被净化的格子（转化/石墩/风车）生成 N 枚 P1 金币奖章（`assets/art/coin_medal.png`，最近邻），沿二次贝塞尔弧线、缩放 + 旋转飞向顶部货币槽；货币槽在首枚到达时轻微放大脉冲；动画约 0.72s，单次最多 10 枚，同时播放 `coin_clink` 金币入袋音效。商店购买成功则播放 `coin_game_touch`。
- **顶部安全区**：对局顶部 44px、主菜单 124px、其余页面 44px 的空白，避免前置摄像头/刘海挡住 HUD；教学浮层顶部提示同步下移到 48px。
- **对局状态卡**：棋盘下方新增状态卡（当前提示、回合、目标/本关/难度/提示数、操作提示），与道具/小动物栏、顶部/底部留白一起居中排布，消除棋盘与道具栏之间的大块空白；顶部/底部只保留相机安全区与均衡留白。
- **P2 Boss**：蘑菇大王对话立绘改为 P2（`精灵-0001.png`，16×21 像素 sprite），按最近邻放大到 160px 高；旧 256×256 插画存档在 `assets/art/source/boss_mushroom_illustration.png`。
- **HUD 货币图标**同步换成 P1 金币奖章。

## 四、像素素材（延续 v3）

原始两张素材保留在 `assets/art/source/`，按坐标切割到 `assets/art/pixel/`：

| 素材 | 尺寸 | 映射 |
|---|---|---|
| piece_01–05 | 14×14 | 我方：村民、石墩幼兽、叶蛙、绒尾灵鼬、木灵狼 |
| piece_06–10 | 14×14 | 侵蚀方：同种类紫色版 |
| tile_01 / tile_02 | 16×16 | 普通格 / 特殊格（固定格、乱流格） |
| board_8 / board_10 | 138×138 / 170×170 | 8×8（8×16+10）/ 10×10（10×16+10） |
| item_01–05 | 14×14 等 | 锤子 / 圣盾 / 炸弹 / 圣光 / 风车 |
| item_base | 118×6 | 道具栏底座；小动物栏复用并绿色调 |

整数倍最近邻：8×8 ×5（690px）、10×10 ×4（680px）；棋子 14×14 居中；格子无缝；底板完整保留。

## 五、核心规则

- 我方白色、侵蚀黑色，侵蚀先手；夹子净化；固定格 / 乱流格；45 秒计时（7 秒警告，超时累计判负）；提示 5/3/1。
- 夹子锚点必须是「旧子」：本轮刚转化的新子不能作为夹子另一端，下一回合起才可当锚点。回合开始（阶段①）转化的单位本轮算旧子，部署后转化的（阶段②③）算新子。
- 提示同轮只生效一次；重复点击不扣次数、不改结果。
- 小动物：叶蛙（免疫一次）、石墩幼兽（随机转化相邻 1 个）、绒尾灵鼬（直接变敌方 + 额外回合）、木灵狼（覆盖部署）。
- 道具：锤子（敲碎任意单位，含圣光）、风车（周围变化跟转）、圣盾（免疫一次）、圣光（不可转化，可被锤/炸弹摧毁）、炸弹（空格可放，清 8 格）。
- 蘑菇大王：玩家本轮转化 ≤4 时行动结束长一朵蘑菇；蘑菇占格不可部署、不可转化、可被炸弹清除；≥5 朵全部变成侵蚀村民。
- 商店：暂停计时并恢复剩余；替换道具 15 / 小动物 11；一次可买多个；货币不足提示。

## 六、存档

- 存档内容：`story_stage`（1–5）、`story_phase`（dialogue/battle/ending）、`battle_act`、难度、教程完成标记、战绩。
- 存档点：每幕对话结束进入战斗前；每关通关后。
- 主菜单“继续”显示当前进度：战斗阶段直接进关卡，对话阶段进入对应剧情，结局阶段进入“旅途已经结束”窗口。

## 七、工程结构

```
列棋（仓库根目录）
├─ project.godot / export_presets.cfg      # 列棋 / v4.3.0 / ICO 图标
├─ requirements-tools.txt                  # 工具链 Python 依赖与外部环境清单
├─ scenes/          # menu / story / difficulty / game / settings / about / rules
├─ scripts/
│  ├─ autoload/game_settings.gd            # 存档、剧情阶段
│  ├─ autoload/audio.gd                    # 4 首 BGM + 18 个音效、交叉淡入淡出
│  ├─ core/reversi_engine.gd               # 棋盘、蘑菇、炸弹
│  ├─ core/catalog.gd / dialogue_data.gd
│  └─ ui/ story.gd / game.gd / board_view.gd / shop_panel.gd / ...
├─ assets/
│  ├─ art/source/                          # 两张像素素材 + ICO 原图
│  ├─ art/pixel/                           # 切割素材
│  ├─ art/boss_mushroom.png                # P2 Boss 立绘（16×21）
│  ├─ art/cover/                           # ICO 封面、splash、自适应图标
│  ├─ art/coin_medal.png                   # P1 金币奖章
│  ├─ art/icon_p1/                         # 旧 P1 插画备用图标（本版未用）
│  ├─ audio/bgm/                           # 4 首 OGG
│  ├─ audio/sfx/                           # 16 个 WAV（7 真实录音 + 9 补充）+ 2 个金币原样 MP3
│  ├─ dialogues/0000–0005.csv
│  └─ fonts/                               # Noto Sans SC 子集
├─ tools/
│  ├─ slice_pixel_assets.py / gen_pixel_extra.py
│  ├─ gen_sfx_v2.py                        # 本次音效
│  ├─ build_apk.ps1 / patch_template_label.py
│  ├─ qa_logic.gd  qa_story.gd  qa_auto.gd
│  ├─ qa_flow.gd + qa_flow_monitor.gd
│  ├─ qa_v3.gd  qa_v4.gd  qa_v5.gd  qa_tutorial.gd
│  ├─ qa_shots_v3.gd  qa_layout.gd  qa_boss.gd  qa_ending.gd
│  ├─ qa_fixes.gd                          # 修复专项回归
│  └─ qa_touch.gd                          # 真实触摸输入门禁（手机按钮可点）
├─ docs/screenshots/ + docs/pixel_preview_*.png
└─ build/                                  # 列棋.apk / 列棋_源码_v4.3.0.zip / 校验日志
```

## 八、构建与验收

```powershell
# 在项目根目录（含 project.godot）执行；godot 指 Godot 4.6.3 可执行文件
powershell -ExecutionPolicy Bypass -File "tools\build_apk.ps1" -ProjectRoot .

& godot --headless --path . res://tools/qa_logic.tscn
& godot --path . --resolution 720x1280 res://tools/qa_story.tscn
& godot --path . --resolution 720x1280 res://tools/qa_auto.tscn
& godot --path . --resolution 720x1280 res://tools/qa_flow.tscn
& godot --path . --resolution 720x1280 res://tools/qa_v3.tscn
& godot --path . --resolution 720x1280 res://tools/qa_v4.tscn
& godot --path . --resolution 720x1280 res://tools/qa_v5.tscn
& godot --path . --resolution 720x1280 res://tools/qa_tutorial.tscn
& godot --path . --resolution 720x1280 res://tools/qa_shots_v3.tscn
& godot --path . --resolution 720x1280 res://tools/qa_fixes.tscn
& godot --path . --resolution 720x1280 res://tools/qa_touch.tscn
```

所有 QA 脚本启动时都会调用 `GameSettings.enable_qa_save()` 切换到 `user://settings_qa.cfg`，
不会读写玩家真实存档；退出码依 `_fails` 决定，失败时非零。
截图类 QA（story/shots/layout/fixes 等）需要窗口模式，纯逻辑与对局 QA 可用 `--headless`。

**验收结果**：

- `qa_logic`：**78/78 PASS**（开局、夹子、圣盾/圣光、四种小动物、道具、蘑菇、阶段、三档 AI）。
- `qa_story`：**8/8 PASS**（逐字、点击、立绘高亮/变暗）。
- `qa_auto`：**1/1 PASS**（5 秒自动下一句）。
- `qa_flow`：**15/15 PASS**（0000→战斗1→0001/0002→难度→战斗2→0003/0004→难度→Boss→0005→结局，含存档）。
- `qa_v3`：**11/11 PASS**（商店计时、直购 3 个、炸蘑菇、绒尾灵鼬、蘑菇 5 朵转化）。
- `qa_v4`：**18/18 PASS**（商店 UI 多买、长按效果且计时不停、炸弹空格、重开弹窗切换难度/×、外点关闭、小尖尖、P2 立绘）。
- `qa_v5`：**20/20 PASS**（18 个音效文件/缓存、四首 BGM 切换、对局 battle 轨、提示同轮不重复扣次数/不改结果、1 秒黑屏、状态卡、金币飞行生成/回收）。
- `qa_tutorial`：**6/6 PASS**。
- `qa_boss` / `qa_ending` / `qa_layout` / `qa_shots_v3`：**全部 PASS**。
- `qa_fixes`：**24/24 PASS**（BGM 交叉淡入后非静音、AI 终局从当前行动方计价、狗撞盾只判定一次、悔棋快照跨局清空、广告悔棋恢复、充值页选金额无效果、两个金币原样 MP3 可加载且金币动画播放 `coin_clink`）。
- `qa_touch`：**3/3 PASS**（`emulate_mouse_from_touch` 开启、`InputEventScreenTouch` 经触摸转鼠标可触发标准 `Button.pressed`、同一次触摸产生 ScreenTouch + 模拟 MouseButton 两组事件）。这是手机首页全部按钮失效回归的专项门禁：旧 QA 用 `emit_signal("pressed")` 绕过输入层测不出来，本脚本走真实输入路径；反向验证把该配置改成 `false` 时 3 项全 FAIL。**必须窗口模式运行**，headless 下 GUI 不分发输入。
- 截图：22 张界面 + 3 张布局（720×1280）+ 1 张拼图，共 26 张；布局检查无溢出。
- APK：`com.dsh.reversi` / versionCode 10 / 4.3.0 / label **列棋** / portrait / arm64 / VIBRATE；6 个 CSV、4 首 BGM、18 个音效已打包；apksigner 通过。

**素材生成工具的唯一权威管线**：音效以 `tools/gen_sfx_v2.py` 为准（`tools/audio_source/` 是只读原件）；`tools/gen_audio.py` 是早期版本，会覆盖 `assets/audio/sfx/` 与 `assets/audio/manifest.json`，**不要在当前工程上运行**。字体用 `tools/make_font.py`（依赖 fontTools，源字体可用环境变量 `NOTO_SANS_SC_VF` 指定）。

**构建说明**：

- Android 导出**默认使用 Godot 官方模板**（`custom_template/debug|release` 留空），任何装好 4.6.3 导出模板的机器都能直接导出；应用名由 `package/name="列棋"` 决定。如需模板级定制（把 `resources.arsc` 里的默认名 `ExportTest` 改成「列棋」），运行 `python tools/make_android_template.py --set-preset`，它会从官方模板生成 `tools/android_template/lieqi_template*.apk` 并把 `res://` 相对路径写回预设；这两个 APK 体积 100 MB+，已被 `.gitignore` 排除，不进仓库。
- CSV 的 `.import` 设置为 `importer="keep"`，APK 内保留原始 CSV，运行时按 id 读取。
- BGM 由 MP3 转 OGG（Vorbis q4）；音效主要为 `tools/gen_sfx_v2.py` 生成的 44.1 kHz 16-bit WAV，两个金币音效为用户提供的原样 MP3，直接进包不转码。
- `tools/build_apk.ps1` 的项目根、Godot、Android SDK 三个参数默认留空：按脚本所在位置、`GODOT_EXE`、`ANDROID_HOME` / `ANDROID_SDK_ROOT` 及常见安装路径自动探测，换机器不用改脚本。
- 导出预设的 `exclude_filter` 已排除 `assets/art/source/*` 与 `assets/art/icon_p1/*`（制作期素材，运行时不加载），APK 相应减小。
- 字体子集（约 1061 字）包含 6 个 CSV 与所有 UI 文案；新增文案写入后需用 `make_font.py` 重建，并用 `Font.has_char()` 校验不缺字。
- 工具链 Python 依赖见 `requirements-tools.txt`（Python 3.10+）；外部还需 Godot 4.6.3、Android SDK build-tools 与 Java 8+（apksigner 用，装好后设置 `JAVA_HOME` 并把 `%JAVA_HOME%\bin` 加入 PATH）。

## 九、与文档的差异 / 取舍

1. **游戏名 / 包名**：显示名与应用名改为“列棋”，包名仍为 `com.dsh.reversi`，可直接覆盖旧版安装；仓库目录名已统一为 `lieqi`。
2. **ICO 只有 16×16**：桌面图标、启动封面、菜单封面均最近邻放大，呈像素块状；如需高清图标请提供更大尺寸。
3. **P1 / P2**：P1（1254×1254 金币奖章）用于金币动画与 HUD 货币图标；蘑菇大王立绘改用 P2（16×21 像素 sprite，最近邻放大）；桌面图标仍为 ICO。
4. **音效**：按 BGM 的 A/D 小调与温暖原声风格重做，采用拨弦/钟片/木质敲击/短混响；不使用采样，风格是“接近”而非完全同源。
5. **长按效果气泡**：采用游戏内对话框的深色样式（文档示例为浅绿草图）；只显示效果，不显示名称/价格，倒计时继续。
6. **对话文件**：六段按“前/后/前/后/前/后”使用；舞台 2 = 0001+0002，舞台 3 = 0003+0004，舞台 4 = 0005。
7. **AI 商店**仍以预置道具/小动物模拟；未做真机实测（当前无连接设备）。
8. **源码 ZIP**：包含 `project.godot`、`scenes/`、`scripts/`、`assets/`、`tools/`（含 `tools/audio_source/` 的原始 MP3 与 `来源与许可.txt`）、`docs/`（含 `audio_licenses.txt`）、`README.md`、`export_presets.cfg`；不包含 `.godot` 导入缓存与 `build/` 产物。

## 十、素材与授权

- **像素素材**：用户提供的 `棋盘 - 副本.png`、`道具 - 副本.png`，仅按坐标切割与最近邻显示。
- **桌面图标 / 启动封面**：`精灵-0001.ico`（16×16）原样保留，最近邻放大。
- **Boss 立绘**：P2 `精灵-0001.png`（16×21 像素 sprite，最近邻放大）；旧 256×256 插画存档在 `assets/art/source/boss_mushroom_illustration.png`。
- **金币**：P1 `像素金色金币奖章.png`（`assets/art/coin_medal.png`，1254×1254）。
- **BGM**：用户提供的 3 首剧情 MP3 + 1 首对局 BGM（转为 OGG，未改调/裁剪）。
- **音效**：7 个用户提供的真实录音（Mixkit / SoundBible，CC BY 3.0 署名见上）+ 9 个 `tools/gen_sfx_v2.py` 补充合成音效 + 2 个用户提供的原样金币 MP3（Mixkit #1993 / #3217，免署名）；完整许可见 `docs/audio_licenses.txt` 与随包的 `assets/audio/LICENSES.txt`。
- **补充像素图**：`tools/gen_pixel_extra.py`（村民/玩家像素立绘、蘑菇标记）；背景/图标：`gen_art.py`、`gen_art_v2.py`。
- **字体**：Noto Sans SC（SIL Open Font License 1.1），`make_font.py` 生成子集。
- **代码**：本项目原创；Godot 引擎与 Android 模板遵循各自许可。

## 十一、版权与许可

**版权所有 (c) 2026 李子桐。保留所有权利（All Rights Reserved）。**

本作品（源代码、场景配置、像素美术、程序化背景与图标、剧情文本、音频编排、文档与截图）的著作权归李子桐所有。**未经书面许可，不得复制、修改、分发、商用或创作衍生作品。** 完整条款见仓库根目录的 [`LICENSE`](LICENSE)。

第三方素材按其原许可单独授权，不受上述限制：

| 素材 | 许可 | 要求 |
|---|---|---|
| 音效 Crumbling (Mike Koenig) / Blast (SoundBible.com) | CC BY 3.0 | **必须署名** |
| 音效 click_button / click_dialog / place_piece / flip_piece / coin_clink / coin_game_touch | Mixkit Free License | 免署名 |
| 音效 countdown_7s (Ticking Clock, KevanGC) | Public Domain | 免署名 |
| 字体 Noto Sans SC | SIL Open Font License 1.1 | 保留许可文件 |
| 引擎 Godot Engine 4.6.3 | MIT | 保留许可文件 |

来源与许可原文见 `docs/audio_licenses.txt`；CC BY 署名随包放在 `assets/audio/LICENSES.txt`；OFL/MIT 全文见 `LICENSES/`。
