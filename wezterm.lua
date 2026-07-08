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

-- 状态栏配置
wezterm.on("update-status", function(window, pane)
	-- 1. 时间显示 (确保格式正确)
	local date = wezterm.strftime("%H:%M:%S")

	-- 2. 电池电量 (增加保底逻辑)
	local battery_info = "🔌 AC" -- 默认显示插电状态
	local batteries = wezterm.battery_info()
	if batteries and #batteries > 0 then
		for _, b in ipairs(batteries) do
			battery_info = string.format("🔋 %.0f%%", b.state_of_charge * 100)
		end
	end

	-- 3. 当前工作目录 (增加 nil 检查)
	local cwd = "📁 ~"
	local cwd_uri = pane:get_current_working_dir()
	if cwd_uri then
		local path = cwd_uri.file_path
		cwd = "📁 " .. path:gsub(os.getenv("HOME") or "", "~")
	end

	-- 4. 最终渲染
	window:set_right_status(wezterm.format({
		{ Foreground = { AnsiColor = "Grey" } },
		{ Text = cwd .. "  " },
		{ Foreground = { AnsiColor = "Yellow" } },
		{ Text = battery_info .. "  " },
		{ Foreground = { AnsiColor = "Blue" } },
		{ Text = date .. "  " },
	}))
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
