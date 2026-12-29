class_name Palette
extends RefCounted
## 全局色板 —— 唯一改色入口。
## 微观线 = 冷底荧光高对比；现实线 = 亮底低饱和 + 暖橙行动色。
## 换肤（如后期 A「显微镜水彩」皮肤）只改本文件，UI/场景不返工。

# ---- 微观线「菌城」（冷底荧光）----
const MICRO_BG_TOP := Color("#1B2A4A")       # 主背景
const MICRO_BG_MID := Color("#14203C")       # 深层背景/阴影（渐变中段）
const MICRO_BG_BOTTOM := Color("#0C1626")    # 最深层（渐变底/暗角）
const MICRO_BENEFICIAL := Color("#B8E62E")   # 有益菌
const MICRO_NEUTRAL := Color("#4EC9E8")      # 中性菌
const MICRO_HARMFUL := Color("#E85C8A")      # 有害菌
const MICRO_TEXT := Color("#ECEFF1")         # 正文/线稿白

# ---- 现实线（亮底低饱和 + 暖橙）----
const REALITY_BG_TOP := Color("#ECEFF1")     # 主背景
const REALITY_BG_BOTTOM := Color("#C9D3D8")  # 渐变底（#ECEFF1 的深一档衍生）
const REALITY_ACCENT := Color("#FF7043")     # 行动橙（外卖/按钮/角标）
const REALITY_TEXT := Color("#263238")       # 石墨/现实线文字

# ---- 通用 UI（双线共用）----
const GRAPHITE := Color("#263238")           # 石墨：深色面板底、现实线文字
const FOG := Color("#90A4AE")                # 雾蓝：次级文字、disabled 文字
const WARN := Color("#FFD54F")               # 警示黄：焦点环、「动物实验」标签、C 档徽章
const PANEL_BG := Color("#14203C")           # 深色面板底
const PANEL_BG_ALPHA := 0.94
const PANEL_BORDER := Color("#4EC9E8")       # 面板描边（中性菌青蓝）
const HOVER_BG := Color("#243866")           # 按钮 hover 底
const PRESSED_BORDER := Color("#2E9CB8")     # 按钮 pressed 描边
const ACCENT_PRESSED := Color("#D95B31")     # 行动橙 pressed/描边
const ACCENT_HOVER := Color("#FF8A64")       # 行动橙 hover 底

# ---- 证据等级徽章（A→E，不用红系避免与有害菌语义冲突）----
const BADGE_A := Color("#B8E62E")
const BADGE_B := Color("#4EC9E8")
const BADGE_C := Color("#FFD54F")
const BADGE_D := Color("#90A4AE")
const BADGE_E := Color("#6B7680")

# ---- HUD 文字色（bbcode 用）：深色药丸底上对比度 ≥4.5:1 ----
# 压力/有害色 #E85C8A 在 #14203C 上只有 3.35:1，文字改用同色系提亮版；
# 场景/图标仍用 MICRO_HARMFUL 原始编码，只有 HUD 文字提亮。
const HUD_TEXT_BALANCE := "#B8E62E"
const HUD_TEXT_BARRIER := "#4EC9E8"
const HUD_TEXT_STRESS := "#FF8FA8"
