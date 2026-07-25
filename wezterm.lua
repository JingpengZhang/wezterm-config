local wezterm = require("wezterm")
local config = wezterm.config_builder()


config.font_size = 14.0

config.line_height = 1.2

-- 调试用：在事件日志中显示按键事件
-- 按 Cmd+Shift+L 或运行 `wezterm cli spawn` 打开 debug overlay 查看
config.debug_key_events = true

-- 隐藏标题栏
config.window_decorations = "RESIZE"

-- 开启 Tab Bar
-- config.enable_tab_bar = true

-- 热键前缀
config.leader = { key = "b", mods = "CTRL", timeout_milliseconds = 1000 }

-- 面板分割线颜色
config.colors = {
  split = "#228b22",
}

-- 分割线加粗（同时会影响下划线等线条粗细）
config.underline_thickness = "2px"

-- Tab Bar 样式：保留原生 fancy，只改标题栏配色
config.use_fancy_tab_bar = true
config.tab_max_width = 28
config.show_tab_index_in_tab_bar = false
config.hide_tab_bar_if_only_one_tab = true

config.window_frame = {
	active_titlebar_bg = "#1a1b26",
	inactive_titlebar_bg = "#1a1b26",
}

config.colors.tab_bar = {
	background = "#1a1b26",
	inactive_tab_edge = "#575757",
}

-- 自定义 Tab 标题：显示序号 + 缩短标题
wezterm.on("format-tab-title", function(tab, tabs, panes, config, hover, max_width)
	local index = tab.tab_index + 1
	local title = tab.active_pane.title
	if #title > 20 then
		title = title:sub(1, 18) .. "…"
	end
	return {
		{ Text = " " .. index .. ": " .. title .. " " },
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
	-- 切换窗格
	{
		key = "h",
		mods = "LEADER",
		action = wezterm.action.ActivatePaneDirection("Left"),
	},
	{
		key = "l",
		mods = "LEADER",
		action = wezterm.action.ActivatePaneDirection("Right"),
	},
	{
		key = "k",
		mods = "LEADER",
		action = wezterm.action.ActivatePaneDirection("Up"),
	},
	{
		key = "j",
		mods = "LEADER",
		action = wezterm.action.ActivatePaneDirection("Down"),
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
		local battery_icon = nf.fa_plug
		local battery_text = "AC"
		local battery_color = "#9ca3af"
		local batteries = wezterm.battery_info()
		if batteries and #batteries > 0 then
			local b = batteries[1]
			local pct = b.state_of_charge * 100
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
