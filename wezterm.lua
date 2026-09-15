local wezterm = require("wezterm")
local config = wezterm.config_builder()

config.font_size = 16.0

-- 调试用：在事件日志中显示按键事件
-- 按 Cmd+Shift+L 或运行 `wezterm cli spawn` 打开 debug overlay 查看
config.debug_key_events = true

-- 隐藏标题栏
-- config.window_decorations = "RESIZE"

-- 开启 Tab Bar
config.enable_tab_bar = true

-- 热键前缀
config.leader = { key = "b", mods = "CTRL", timeout_milliseconds = 1000 }

-- 面板分割线颜色
config.colors = {
  split = "#228b22",
}

-- 非当前窗格不做任何视觉处理（1.0 = 保持不变）
--
-- 这里记录一次完整的调查结论，避免以后重复试错：
-- 1. WezTerm 只能变换"非当前窗格"，没有 active_pane_hsb
--    （实测该字段会被配置校验器拒绝；官方 Discussion #3337 也确认面板级无法覆盖配置）
-- 2. 在近黑主题下，这套 HSB 乘法几乎无用武之地：
--      降亮度 -> 背景本就贴近纯黑，没有变暗空间，而且会牺牲 agent 输出的可读性
--      降饱和 -> 背景饱和度仅 ~0.12，乘几倍都还是灰的，看不出任何偏色
--      提亮度 -> 确实有效，但结果是"非当前窗格更亮更显眼"，主次颠倒
-- 3. 结论：窗格级视觉区分在 WezTerm 原生能力内走不通
--    -> 改用 PaneSelect（LEADER + e）按需查看焦点，见下方快捷键
config.inactive_pane_hsb = {
	hue = 1.0,
	saturation = 1.0,
	brightness = 1.0,
}

-- 分割线加粗（同时会影响下划线等线条粗细）
config.underline_thickness = "2px"

-- Tab Bar 样式：保留原生 fancy，只改标题栏配色
config.use_fancy_tab_bar = true
-- 放宽上限，让"列出所有窗格"的标题有足够空间
-- 实际每个窗格分到多少字符由下面的 format-tab-title 按可用宽度动态算
-- 设得足够大 = "尽量占满 tab 栏可用宽度"，窗口不够宽时会被窗口宽度自然限制住
config.tab_max_width = 400
config.show_tab_index_in_tab_bar = false
-- 必须常显：你的场景是「单 tab 多 pane」，若只在一个 tab 时隐藏，
-- 焦点指示器就没地方显示了
config.hide_tab_bar_if_only_one_tab = false

config.window_frame = {
	active_titlebar_bg = "#1a1b26",
	inactive_titlebar_bg = "#1a1b26",
}

config.colors.tab_bar = {
	background = "#1a1b26",
	inactive_tab_edge = "#575757",
}

-- 单个码点的显示宽度：CJK / 全角 / emoji 在终端里占 2 列
local function codepoint_width(cp)
	if cp >= 0x1F300 and cp <= 0x1FAFF then
		return 2 -- emoji
	elseif cp >= 0x1100 and cp <= 0x115F then
		return 2 -- 谚文字母
	elseif cp >= 0x2E80 and cp <= 0xA4CF then
		return 2 -- CJK 部首 / 假名 / 汉字 / 彝文
	elseif cp >= 0xAC00 and cp <= 0xD7A3 then
		return 2 -- 谚文音节
	elseif cp >= 0xF900 and cp <= 0xFAFF then
		return 2 -- CJK 兼容
	elseif cp >= 0xFE30 and cp <= 0xFE6F then
		return 2 -- CJK 兼容形式
	elseif cp >= 0xFF00 and cp <= 0xFF60 then
		return 2 -- 全角字符
	elseif cp >= 0x20000 then
		return 2 -- CJK 扩展
	end
	return 1
end

-- 逐个返回 UTF-8 码点（同时给出原始字节片段，便于原样拼回）
local function utf8_chars(s)
	local i = 1
	return function()
		if i > #s then
			return nil
		end
		local b = s:byte(i)
		local cp, len
		if b < 0x80 then
			cp, len = b, 1
		elseif b < 0xE0 then
			cp, len = b - 0xC0, 2
		elseif b < 0xF0 then
			cp, len = b - 0xE0, 3
		else
			cp, len = b - 0xF0, 4
		end
		if i + len - 1 > #s then
			return nil -- 末尾残缺字节，丢弃
		end
		for k = 1, len - 1 do
			cp = cp * 64 + s:byte(i + k) - 0x80
		end
		local out = s:sub(i, i + len - 1)
		i = i + len
		return out, cp
	end
end

local function display_width(s)
	local total = 0
	for _, cp in utf8_chars(s) do
		total = total + codepoint_width(cp)
	end
	return total
end

-- 按「显示宽度」截断（不是按字节、也不是按码点）
-- 后者对中文会翻倍算错，按字节则会把多字节字符切成乱码
-- 返回截断结果和是否发生了截断
local function truncate_width(s, max_cols)
	local out, cols = {}, 0
	for ch, cp in utf8_chars(s) do
		local w = codepoint_width(cp)
		if cols + w > max_cols then
			return table.concat(out), true
		end
		out[#out + 1] = ch
		cols = cols + w
	end
	return table.concat(out), false
end

-- 自定义 Tab 标题：列出该 tab 下所有窗格，当前聚焦的那个反色高亮
-- 这是「焦点指示器」：WezTerm 原生无法高亮当前窗格（详见 inactive_pane_hsb 处说明），
-- 所以把焦点信息放到 tab 栏上，常驻可见、内容零改动
wezterm.on("format-tab-title", function(tab, tabs, panes, config, hover, max_width)
	local ok, result = pcall(function()
		local active = tab.active_pane
		local active_id = active and active.pane_id

		-- 优先用 pane_id 比对；不同版本字段名可能是 is_active / is_active_pane，都兜一下
		local function pane_is_active(p)
			if active_id ~= nil and p.pane_id ~= nil then
				return p.pane_id == active_id
			end
			return p.is_active == true or p.is_active_pane == true
		end

		local list = tab.panes or {}
		if #list == 0 then
			return nil -- 拿不到窗格列表，交给下面的兜底分支
		end

		-- 把可用宽度「平分 + 铺满」：每个窗格固定占一段等宽的区域
		-- 标题短就用空格补齐，这样段宽不随标题长短跳动，整条 tab 始终铺满可用宽度
		-- 每段结构：[前导空格1][标记1: ◆或空格][标题区 title_cols][尾空格1] = title_cols + 3
		-- 令段宽 seg = title_cols + 3，则要求 #list * seg <= avail
		local prefix = " " .. (tab.tab_index + 1) .. ": "
		local avail = (max_width or 80) - display_width(prefix)
		local seg = math.floor(avail / #list)
		if seg < 4 then
			seg = 4 -- 实在太窄，平分不下，交给 tab 栏自己截断
		end
		local title_cols = seg - 3
		if title_cols < 1 then
			title_cols = 1
		end

		local out = {
			{ Background = { Color = "#1a1b26" } },
			{ Foreground = { Color = "#7dcfff" } },
			{ Text = prefix },
		}

		for _, p in ipairs(list) do
			local title = p.title or "?"
			local truncated
			-- 留 1 列给省略号
			title, truncated = truncate_width(title, title_cols - 1)
			if truncated then
				title = title .. "…"
			end
			-- 标题不足段宽时用空格补齐，让每段严格等宽
			local pad = title_cols - display_width(title)
			local fill = pad > 0 and string.rep(" ", pad) or ""
			if pane_is_active(p) then
				table.insert(out, { Background = { Color = "#7aa2f7" } })
				table.insert(out, { Foreground = { Color = "#1a1b26" } })
				table.insert(out, { Attribute = { Intensity = "Bold" } })
				table.insert(out, { Text = " ◆" .. title .. fill .. " " })
				table.insert(out, { Attribute = { Intensity = "Normal" } })
			else
				table.insert(out, { Background = { Color = "#1a1b26" } })
				table.insert(out, { Foreground = { Color = "#565f89" } })
				table.insert(out, { Text = "  " .. title .. fill .. " " })
			end
		end

		return out
	end)

	if ok and result then
		return result
	end

	-- 兜底：字段不可用时退回原来的单标题显示，保证 tab 栏不会显示异常
	local title = (tab.active_pane and tab.active_pane.title) or ""
	if #title > 20 then
		title = title:sub(1, 18) .. "…"
	end
	return {
		{ Text = " " .. (tab.tab_index + 1) .. ": " .. title .. " " },
	}
end)

local function create_claude_dev_layout(window, pane)
	-- 1. 首先向右拆分，左侧保留 60%
	-- 这里 size = 0.4 指的是右侧新生成的窗格占据剩余的 40%
	local tab = window:active_tab()
	local left_pane = pane
	local right_top_pane = left_pane:split({
		direction = "Right",
		size = 0.4,
	})

	-- 2. 在右侧窗格下方拆分，上下平分 (各占右侧的 50%)
	-- 这样右上占据 20% 总宽度，右下占据 20% 总宽度
	local right_bottom_pane = right_top_pane:split({
		direction = "Bottom",
		size = 0.8,
	})

	-- 3. (可选) 自动设置标题和发送初始命令
	tab:set_title("🤖 Claude Dev")

	-- 左侧通常打开编辑器
	left_pane:send_text("nvim .\n")

	-- 右上用于运行命令 (如 bun run dev)
	right_top_pane:send_text("# Run commands here\n")

	-- 右下可以运行 claude-code 或相关的 CLI 工具
	right_bottom_pane:send_text("# Claude CLI\n")
end

-- 快捷键
config.keys = {
	-- 从右侧新建左右分屏
	{
		key = "RightArrow",
		mods = "CTRL|SHIFT",
		action = wezterm.action.SplitPane({
			direction = "Right",
			size = { Percent = 50 },
		}),
	},
	-- 从左侧新建左右分屏
	{
		key = "LeftArrow",
		mods = "CTRL|SHIFT",
		action = wezterm.action.SplitPane({
			direction = "Left",
			size = { Percent = 50 },
		}),
	},
	-- 从下方新建上下分屏
	{
		key = "DownArrow",
		mods = "CTRL|SHIFT",
		action = wezterm.action.SplitPane({
			direction = "Down",
			size = { Percent = 50 },
		}),
	},
	-- 从上方新建上下分屏
	{
		key = "UpArrow",
		mods = "CTRL|SHIFT",
		action = wezterm.action.SplitPane({
			direction = "Up",
			size = { Percent = 50 },
		}),
	},
	-- 切换全屏
	{
		key = "Enter",
		mods = "CMD",
		action = wezterm.action.ToggleFullScreen,
	},
	-- 显式禁用 Option + Enter（Meta + Enter），解决 Claude Code 快捷键冲突的问题
	{
		key = "Enter",
		mods = "OPT",
		action = wezterm.action.DisableDefaultAssignment,
	},
	-- 窗格缩放
	{
		key = "z",
		mods = "LEADER",
		action = wezterm.action.TogglePaneZoomState,
	},
	-- 窗格总览：带编号缩略图，方向键/数字选择跳转
	-- 因为非当前窗格不再变暗，用它按需确认焦点在哪
	{
		key = "e",
		mods = "LEADER",
		action = wezterm.action.PaneSelect({
			mode = "Activate",
			alphabet = "1234567890",
			show_pane_ids = true,
		}),
	},

	-- claude code 开发布局
	{
		key = "c",
		mods = "LEADER",
		action = wezterm.action_callback(create_claude_dev_layout),
	},
	-- 进入复制模式
	{
		key = "[",
		mods = "LEADER",
		action = wezterm.action.ActivateCopyMode,
	},
	-- workspace 切换
	{
		key = "w",
		mods = "LEADER",
		action = wezterm.action.ShowLauncherArgs({ flags = "WORKSPACES" }),
	},
	{
		key = "W",
		mods = "LEADER",
		action = wezterm.action.PromptInputLine({
			description = wezterm.format({
				{ Attribute = { Intensity = "Bold" } },
				{ Text = "Enter name for new workspace" },
			}),
			action = wezterm.action_callback(function(window, pane, line)
				if line then
					window:perform_action(wezterm.action.SwitchToWorkspace({ name = line }), pane)
				end
			end),
		}),
	},
	{
		key = "n",
		mods = "LEADER",
		action = wezterm.action.SwitchWorkspaceRelative(1),
	},
	{
		key = "p",
		mods = "LEADER",
		action = wezterm.action.SwitchWorkspaceRelative(-1),
	},
}

-- 切换窗格：Ctrl + Cmd + 方向键
for i = 1, 4 do
	local dir = ({ "Left", "Right", "Up", "Down" })[i]
	local key = ({ "LeftArrow", "RightArrow", "UpArrow", "DownArrow" })[i]

	table.insert(config.keys, {
		key = key,
		mods = "CTRL|CMD",
		action = wezterm.action.ActivatePaneDirection(dir),
	})
end

-- 调整分屏大小
for i = 1, 4 do
	local dir = ({ "Left", "Right", "Up", "Down" })[i]
	local key = ({ "LeftArrow", "RightArrow", "UpArrow", "DownArrow" })[i]

	table.insert(config.keys, {
		key = key,
		mods = "LEADER",
		action = wezterm.action.AdjustPaneSize({ dir, 5 }),
	})
end

-- 状态栏配置（workspace / cwd / time / battery，含错误兜底）
wezterm.on("update-status", function(window, pane)
	local ok, status = pcall(function()
		local nf = wezterm.nerdfonts
		local divider = "  │  "

		-- workspace（图标不存在时回退到 ◈）
		local workspace = window:active_workspace()
		local workspace_icon = nf.fa_layer_group or nf.cod_layers or nf.cod_workspace_trusted or "◈"

		-- 当前工作目录，只保留最后两级
		local cwd = "~"
		local cwd_uri = pane:get_current_working_dir()
		if cwd_uri then
			local path = cwd_uri.file_path:gsub(os.getenv("HOME") or "", "~")
			cwd = path:match("([^/]+/[^/]+)$") or path
		end

		-- 日期 + 星期 + 时间
		local date = wezterm.strftime("%a %m-%d %H:%M:%S")

		-- 电量：最右侧
		-- 坑：桌面 Mac（无电池）上 WezTerm 仍会返回一条 state="Empty"、
		-- state_of_charge=NaN 的幽灵记录。NaN 与任何数比较都是 false，
		-- 会一路穿过下面的区间判断落到 else 分支，格式化出来就是 "nan%"。
		-- 所以必须先剔除 NaN，再挑第一条有效记录。
		local function valid_pct(b)
			local soc = b.state_of_charge
			-- NaN 是唯一不等于自身的值，用它来判断
			if type(soc) ~= "number" or soc ~= soc then
				return nil
			end
			return math.max(0, math.min(100, soc * 100))
		end

		local battery_icon = nf.fa_plug
		local battery_text = "AC"
		local battery_color = "#9ca3af"
		for _, b in ipairs(wezterm.battery_info() or {}) do
			local pct = valid_pct(b)
			if pct then
				if b.state == "Charging" then
					battery_icon = nf.fa_bolt
					battery_color = "#facc15"
				elseif pct <= 20 then
					battery_icon = nf.fa_battery_empty
					battery_color = "#f87171"
				elseif pct < 50 then
					battery_icon = nf.fa_battery_quarter
					battery_color = "#facc15"
				else
					battery_icon = nf.fa_battery_full
					battery_color = "#4ade80"
				end
				battery_text = string.format("%.0f%%", pct)
				break -- 多电池时只显示第一条有效的
			end
		end

		return wezterm.format({
			{ Foreground = { Color = "#c084fc" } },
			{ Text = "  " .. workspace_icon .. "  " .. workspace .. "  " },
			{ Foreground = { Color = "#4b5563" } },
			{ Text = divider },
			{ Foreground = { Color = "#7dd3fc" } },
			{ Text = "  " .. nf.cod_folder_opened .. "  " .. cwd .. "  " },
			{ Foreground = { Color = "#4b5563" } },
			{ Text = divider },
			{ Foreground = { Color = "#ffffff" } },
			{ Text = "  " .. nf.fa_clock_o .. "  " .. date .. "  " },
			{ Foreground = { Color = "#4b5563" } },
			{ Text = divider },
			{ Foreground = { Color = battery_color } },
			{ Text = "  " .. battery_icon .. "  " .. battery_text .. "  " },
		})
	end)

	if ok then
		window:set_right_status(status)
	else
		window:set_right_status("status err: " .. tostring(status))
	end
end)

-- 鼠标绑定
config.mouse_bindings = {
	-- CMD + 左键拖动：选择文本（覆盖默认的窗口拖动）
	{
		event = { Drag = { streak = 1, button = "Left" } },
		mods = "CMD",
		action = wezterm.action.ExtendSelectionToMouseCursor("Cell"),
	},
}

return config
