-- Mod Name: Dice Have No Eyes Debug Menu
local supported_build = "2026.11.27-76d72f4"
local entry_path = "src/steam.lua"
local mode_path = "debug-menu/enabled"
local save_path = "debug-menu/data"
-- The save directory shadows the Steam module. Read that entry from the original
-- source directly. The fused EXE uses an ordinary ZIP after its executable stub.
local function little_endian(bytes, position, size)
	local number = 0
	for index = position + size - 1, position, -1 do
		number = number * 256 + bytes:byte(index)
	end
	return number
end

local function read_zip_entry(file)
	local size = assert(file:seek("end"))
	local tail_start = math.max(0, size - 65557)
	assert(file:seek("set", tail_start))
	local tail = assert(file:read("*a"))
	local eocd
	for position = #tail - 21, 1, -1 do
		if tail:sub(position, position + 3) == "PK\5\6"
			and little_endian(tail, position + 20, 2) == #tail - position - 21
		then
			eocd = position
			break
		end
	end
	assert(eocd, "installed game ZIP directory is missing")

	local directory_size = little_endian(tail, eocd + 12, 4)
	local directory_start = tail_start + eocd - 1 - directory_size
	local zip_start = directory_start - little_endian(tail, eocd + 16, 4)
	assert(file:seek("set", directory_start))
	local directory = assert(file:read(directory_size))
	local position = 1
	while position + 45 <= #directory do
		assert(directory:sub(position, position + 3) == "PK\1\2", "invalid game ZIP directory entry")
		local name_length = little_endian(directory, position + 28, 2)
		local extra_length = little_endian(directory, position + 30, 2)
		local comment_length = little_endian(directory, position + 32, 2)
		local name_start = position + 46
		if directory:sub(name_start, name_start + name_length - 1) == entry_path then
			local offset = little_endian(directory, position + 42, 4)
			local compressed_size = little_endian(directory, position + 20, 4)
			local method = little_endian(directory, position + 10, 2)
			assert(file:seek("set", zip_start + offset))
			local header = assert(file:read(30))
			assert(header:sub(1, 4) == "PK\3\4", "invalid game ZIP entry")
			assert(file:seek("cur", little_endian(header, 27, 2) + little_endian(header, 29, 2)))
			local content = assert(file:read(compressed_size))
			if method == 0 then return content end
			assert(method == 8, "unsupported compression in game ZIP entry")
			return love.data.decompress("string", "deflate", content)
		end
		position = name_start + name_length + extra_length + comment_length
	end
	error("missing game file: " .. entry_path)
end

local function original_entry()
	local source = love.filesystem.getSource()
	local file = io.open(source .. "/" .. entry_path, "rb")
	if file then
		local content = file:read("*a")
		file:close()
		return content
	end

	file = assert(io.open(source, "rb"))
	local ok, result = pcall(read_zip_entry, file)
	file:close()
	assert(ok, result)
	return result
end


local function replace(source, marker, replacement)
	local first, last = source:find(marker, 1, true)
	assert(first and not source:find(marker, last + 1, true), "game source changed near " .. marker)
	return source:sub(1, first - 1) .. replacement .. source:sub(last + 1)
end

local stock_source = original_entry()
local function stock_steam(source)
	return assert(loadstring(source, "@" .. entry_path))()
end

if BUILD_ID ~= supported_build then
	print("Dice Have No Eyes Debug Menu was tested on " .. supported_build .. ", running on " .. tostring(BUILD_ID))
end

local fs = love.filesystem
local active = fs.getInfo(mode_path, "file") ~= nil
local labels = {
	en = {
		menu = "Debug Menu",
		title_only = "Main menu only", restart = "Restart game",
		enable = "Restart in Debug Mode?\nDebug runs use a separate save. Steam and star rewards are disabled.",
		disable = "Restart and return to your regular save?",
		failed = "Could not save the debug mode setting:\n%s",
		wallet = "Add shop credit (¥)", coins = "Spawn coins (¥)", score = "Set unbanked points",
		mult = "Set multiplier", slots = "Set energy slots", energy = "Set current energy",
		turns = "Set turns remaining", bust = "Reset busts", heal = "Heal dice",
		dice = "Spawn d6", d8 = "Spawn d8", face = "Set dice face",
		credit = "Shop credit  %s ¥", apply = "Apply", close = "Close  ·  Esc", add = "Add",
		items = "Items", search = "Search by name or ID", empty = "No matching items",
		amount = "Amount (%s–%s)", applied = "Applied", added = "Added %s",
		invalid = "Enter an integer from %s to %s.", too_much = "Shop credit would exceed %s ¥.",
		shop_only = "Shop credit can be adjusted while shopping.",
	},
	ru = {
		menu = "Меню отладки",
		title_only = "В главном меню", restart = "Перезапуск",
		enable = "Перезапустить игру в режиме отладки?\nУ него отдельное сохранение. Steam и награды в звёздах отключены.",
		disable = "Перезапустить игру и вернуться к обычному сохранению?",
		failed = "Не удалось сохранить настройку режима отладки:\n%s",
		wallet = "Пополнить баланс магазина (¥)", coins = "Выдать монеты (¥)", score = "Задать очки до сдачи",
		mult = "Задать множитель", slots = "Задать слоты энергии", energy = "Задать заряд энергии",
		turns = "Задать число ходов", bust = "Сбросить переборы", heal = "Вылечить кости",
		dice = "Добавить d6", d8 = "Добавить d8", face = "Задать грань костей",
		credit = "Баланс магазина  %s ¥", apply = "Применить", close = "Закрыть  ·  Esc", add = "Выдать",
		items = "Предметы", search = "Поиск по имени или ID", empty = "Предметы не найдены",
		amount = "Число (%s–%s)", applied = "Применено", added = "Выдано: %s",
		invalid = "Введи целое число от %s до %s.", too_much = "Баланс превысит %s ¥.",
		shop_only = "В магазине доступно пополнение баланса.",
	},
}

local function strings()
	return labels[require("locale").get_code()] or labels.en
end

local mode = {}

function mode.option(add_button, confirm, state)
	local from_title = state.return_state == nil or state.return_state == "title"
	add_button({
		label = function()
			return from_title and strings().menu or (strings().menu .. "\n" .. strings().title_only)
		end,
		value = function() return TS(active and "yes" or "no") end,
		not_interactive = not from_title,
		click = from_title and function()
			local text = strings()
			confirm({
				title = text.restart,
				message = active and text.disable or text.enable,
				effect = function()
					local ok, err
					if active then
						ok = fs.remove(mode_path)
					else
						ok = fs.createDirectory("debug-menu")
						if ok then ok, err = fs.write(mode_path, "enabled\n") end
					end
					if not ok then
						love.window.showMessageBox(text.menu, text.failed:format(tostring(err or mode_path)), "error")
						return
					end
					love.event.quit("restart")
				end,
			})
		end or nil,
	})
end

local function prepare_debug_session()
	local steam = replace(stock_source, "local should_try = true", "local should_try = false")
	local load_steam = assert(loadstring(steam, "@" .. entry_path))
	local metrics_path = "src/metrics/init.lua"
	local metrics = replace(assert(fs.read(metrics_path)), "METRICS_ENABLED = true", "METRICS_ENABLED = false")
	local load_metrics = assert(loadstring(metrics, "@" .. metrics_path))

	-- The first debug session starts with a copy of the regular save and no saved run.
	local regular = SAVE:get_data()
	local sandbox_source = replace(assert(fs.read("src/save.lua")), 'local save_directory = "data"',
		'local save_directory = "' .. save_path .. '"')
	local load_sandbox = assert(loadstring(sandbox_source, "@src/save.lua"))
	assert(fs.createDirectory(save_path))
	local sandbox = load_sandbox()
	if #sandbox.files == 0 then
		regular.vars.saved_run = nil
		regular.tags.soul_at_stake = nil
		regular.tags.soul_escape_warned = nil
		table.overlay(sandbox, regular)
	end
	return {save = sandbox, steam = load_steam, metrics = load_metrics}
end

local function prepare_patches()
	local sources, loaders = {}, {}
	local function patch(path, transform)
		local source = transform((assert(fs.read(path)):gsub("\r\n", "\n")))
		sources[path] = source
		local name = path:sub(1, -5):gsub("/", ".")
		local chunk = assert(loadstring(source, "@" .. path))
		loaders[name] = chunk
	end

	patch("src/states/options.lua", function(source)
		local marker = 'local are_you_sure = require("src.are_you_sure")(state.k)'
		return "local debug_menu = require(\"src.steam\")\n"
			.. replace(source, marker, marker .. "\n\tdebug_menu.option(add_button, are_you_sure, state)")
	end)

	if active then
		patch("src/states/game.lua", function(source)
			local marker = "state.game_config = game_config"
			return replace(source, marker, marker .. "\n\tstate.debug_menu_credit = nil")
		end)
		patch("src/game_data.lua", function(source)
			local marker = "power_limit = state.powers.limit,"
			return replace(source, marker, marker .. "\n\t\tdebug_menu_credit = state.debug_menu_credit,")
		end)
		patch("src/entities/shop.lua", function(source)
			local balance = "self.start_money + self.money_delta - self.restock_money"
			source = replace(source, balance, balance .. " + (k.state.debug_menu_credit or 0)")
			local change = "local need_change = ui_money.total_money > 0"
			source = replace(source, change, change .. " and not k.state.debug_menu_credit")
			local reroll = "e.inv_region.start_value - ui_money.restock_money < self.current_cost"
			source = replace(source, reroll,
				"e.inv_region.start_value - ui_money.restock_money + (k.state.debug_menu_credit or 0) < self.current_cost")
			local payout = "local owed = math.max(0, ui_money.total_money)"
			return replace(source, payout, [[if k.state.debug_menu_credit then
				k.state.debug_menu_credit = math.max(0, ui_money.total_money)
				ui_money.total_money = 0
				e:publish("shop_done", e)
				return
			end
			]] .. payout)
		end)
	end

	return sources, loaders, active and prepare_debug_session()
end

local ok, sources, loaders, session = pcall(prepare_patches)
if not ok then
	print("Dice Have No Eyes Debug Menu skipped: " .. tostring(sources))
	return stock_steam(stock_source)
end

-- Other mods compile these sources too. Keep their changes layered on ours.
local read = fs.read
function fs.read(path, ...)
	local source = sources[path]
	if source and select("#", ...) == 0 then return source, #source end
	return read(path, ...)
end
table.insert(package.loaders, 2, function(name) return loaders[name] end)

if not active then
	stock_steam(stock_source)
	return mode
end

local sandbox = session.save
local function ignore() end
sandbox.add_stars = ignore
sandbox.add_gold_stars = ignore
SAVE = sandbox
package.loaded["src.save"] = sandbox

-- The Steam DLL and the telemetry worker are never started in a debug session.
session.steam()
package.loaded["src.metrics"] = session.metrics()

local keybinds = require("src.keybinds")
local action_id = "debug_menu"
local default_key = "`"
local used_keys = {}
for _, action in ipairs(keybinds.actions) do
	if not action.solo then used_keys[keybinds:get(action.id)] = true end
end
if used_keys[default_key] and not SAVE.accessibility.key_debug_menu then
	for _, key in ipairs(input.keyboard.all_keys) do
		if key:match("^f%d+$") and not used_keys[key] then
			default_key = key
			break
		end
	end
end
table.insert(keybinds.actions, {id = action_id, label = strings().menu, default = default_key})
if not SAVE.accessibility.key_debug_menu and default_key ~= "`" then
	-- Keep the documented default and move the conflicting action via the
	-- stock binding logic. Preferences belong to the debug save.
	keybinds:set(action_id, "`")
end

local max_credit = 999999999999
local actions = {
	{"wallet", 1, max_credit, 100, function(state, n)
		local next_credit = (state.debug_menu_credit or 0) + n
		if next_credit > max_credit then return strings().too_much:format(max_credit) end
		state.debug_menu_credit = next_credit
	end},
	{"coins", 1, 500, 20, function(state, n) state:add_coins(n) end},
	{"score", 0, 69000000000000, 100, function(state, n)
		state.points.points = n
		if n > 0 and state.points.multiplier == 0 then state.points.multiplier = 1 end
	end},
	{"mult", 0, 1000000, 2, function(state, n) state.points.multiplier = n end},
	{"slots", 0, 30, 5, function(state, n)
		state.powers:modify_limit(n - state.powers.limit)
		state.powers:add_charge(0)
	end},
	{"energy", 0, 30, 3, function(state, n) state.powers:add_charge(n - state.powers.charge) end},
	{"turns", 1, 30, 5, function(state, n) state.stats.turns = n end},
	{"bust", nil, nil, nil, function(state) state.player_bust = 0 end},
	{"heal", nil, nil, nil, function(state)
		for _, v in ipairs(state.player_dice) do
			if not v.item and not v.coin and not v.dice.dead then v.dice.hp = v.dice.max_hp end
		end
	end},
	{"dice", 1, 20, 1, function(state, n)
		for _ = 1, n do state:add_dice({side_effects = {"bust"}}) end
	end},
	{"d8", 1, 20, 1, function(state, n)
		for _ = 1, n do state:add_dice({d8 = true, side_effects = {"bust"}}) end
	end},
	{"face", 1, 20, 6, function(state, n)
		for _, v in ipairs(state.player_dice) do
			if not v.item and not v.coin and not v.dice.dead and n <= #v.dice.side_values then
				v.dice.rolling = false
				v.dice:set_side(n)
			end
		end
	end},
}

local panel = {row = 1, index = 1, top = 1, amount = "100", query = "", focus = "amount"}
local rows_visible = 8
local width, height = 820, 510
local list_x, list_y, list_width = 335, 117, 465
local row_height, row_step = 33, 36
local list_height = (rows_visible - 1) * row_step + row_height
local scrollbar_width = 12
local scrollbar_x = list_x + list_width - scrollbar_width
local row_width = list_width - scrollbar_width - 5

local function metrics_for_panel()
	local w, h = love.graphics.getDimensions()
	local scale = math.min(w / (width + 35), h / (height + 50))
	return scale, (w - width * scale) / 2, (h - height * scale) / 2
end

local function run()
	if game_state and game_state.states and game_state:in_state("game") then
		local state = game_state:current_state()
		if not state.paused and state.machine
			and ((state.current_shop and state.current_shop.ui_money) or state.machine:in_state("player_turn_input")) then
			return state
		end
	end
end

local function fold(value)
	-- Lua's byte-wise lowercasing does not handle Cyrillic.
	return value:lower():gsub("[\208\209][\128-\191]", function(character)
		local code = utf8.codepoint(character)
		if code >= 1040 and code <= 1071 then return utf8.char(code + 32) end
		if code == 1025 then return utf8.char(1105) end
		return character
	end)
end

local function search_items()
	local query = fold(panel.query)
	panel.matches = {}
	for _, item in ipairs(panel.catalogue) do
		if item.key:find(query, 1, true) or item.search:find(query, 1, true) then
			table.insert(panel.matches, item)
		end
	end
	panel.top, panel.index = 1, 1
	panel.scroll_offset = nil
end

local function select_action(index)
	panel.row = index
	panel.amount = tostring(actions[index][4] or "")
	panel.focus = "amount"
	panel.replace_amount = true
	panel.status = nil
end

local function open(state)
	panel.state = state
	panel.status = nil
	panel.catalogue = {}
	for key, config in pairs(require("src.items")) do
		local name = TS(config.name)
		table.insert(panel.catalogue, {key = key, name = name, search = fold(name), frame = config.frame})
	end
	table.sort(panel.catalogue, function(a, b)
		if a.search == b.search then return a.key < b.key end
		return a.search < b.search
	end)
	search_items()
	if state.current_shop then
		select_action(1)
	else
		panel.replace_amount = true
	end
	panel.cursor_visible = love.mouse.isVisible()
	panel.text_input = love.keyboard.hasTextInput()
	love.mouse.setVisible(true)
	love.keyboard.setTextInput(true)
	input:clear()
end

local function close()
	panel.state = nil
	panel.scroll_offset = nil
	love.mouse.setVisible(panel.cursor_visible)
	love.keyboard.setTextInput(panel.text_input)
	input:clear()
end

local function choose_item(index)
	panel.index = math.max(1, math.min(index, #panel.matches))
	panel.top = math.min(panel.index, math.max(panel.top, panel.index - rows_visible + 1))
end

local function scrollbar_thumb()
	local steps = #panel.matches - rows_visible
	if steps <= 0 then return end
	local thumb_height = math.max(24, list_height * rows_visible / #panel.matches)
	local travel = list_height - thumb_height
	return list_y + (panel.top - 1) * travel / steps, thumb_height, travel, steps
end

local function drag_scrollbar(y)
	local _, _, travel, steps = scrollbar_thumb()
	local fraction = math.clamp01((y - panel.scroll_offset - list_y) / travel)
	panel.top = 1 + math.floor(fraction * steps + 0.5)
	panel.index = math.clamp(panel.index, panel.top, panel.top + rows_visible - 1)
end

local function apply_action()
	local action = actions[panel.row]
	local text = strings()
	if panel.state.current_shop and panel.row ~= 1 then
		panel.status = text.shop_only
		return
	end
	local amount = tonumber(panel.amount)
	if action[2] and (not amount or amount < action[2] or amount > action[3]) then
		panel.status = text.invalid:format(action[2], action[3])
		return
	end
	panel.status = action[5](panel.state, amount) or text.applied
end

local function grant_item()
	local entry = panel.matches[panel.index]
	if panel.state.current_shop then
		panel.status = strings().shop_only
	elseif entry then
		panel.state:add_item({item_name = entry.key})
		panel.status = strings().added:format(entry.name)
	end
end

local function label(text, x, y, w, align)
	love.graphics.setColor(0.95, 0.96, 1)
	love.graphics.printf(text, x, y, w, align or "left")
end

local function box(x, y, w, h, selected)
	love.graphics.setColor(selected and 0.25 or 0.13, selected and 0.27 or 0.15, selected and 0.40 or 0.22)
	love.graphics.rectangle("fill", x, y, w, h, 4, 4)
end

local menu_font, item_icon_quad
local function draw_overlay()
	local lg = love.graphics
	lg.push("all")
	lg.setCanvas()
	lg.origin()
	lg.setShader()
	lg.setScissor()
	lg.setBlendMode("alpha")
	local w, h = lg.getDimensions()
	if not menu_font then
		menu_font = lg.newFont("assets/fonts/quicksand/bold.otf", 15)
		menu_font:setFallbacks(lg.newFont("assets/fonts/maruko/MarukoGothicCJKsc-Medium.ttf", 15))
	end
	lg.setFont(menu_font)

	if panel.state then
		local scale, x, y = metrics_for_panel()
		local text = strings()
		local is_shop = panel.state.current_shop
		lg.setColor(0.025, 0.03, 0.055, 0.72)
		lg.rectangle("fill", 0, 0, w, h)
		lg.push()
		lg.translate(x, y)
		lg.scale(scale)
		lg.setColor(0.075, 0.08, 0.12)
		lg.rectangle("fill", 0, 0, width, height, 10, 10)
		label(text.menu, 20, 17, 280)
		label(text.credit:format(panel.state.debug_menu_credit or 0), 280, 17, 360, "center")
		box(674, 11, 126, 29)
		label(text.close, 674, 16, 126, "center")

		for i, action in ipairs(actions) do
			local row_y = 54 + (i - 1) * 31
			box(20, row_y, 294, 28, panel.row == i)
			label(text[action[1]], 29, row_y + 4, 276)
		end
		local action = actions[panel.row]
		if action[2] then
			label(text.amount:format(action[2], action[3]), 20, 432, 294)
			box(20, 453, 164, 31, panel.focus == "amount")
			label(panel.amount, 27, 459, 151)
		end
		box(190, 453, 124, 31)
		label(text.apply, 190, 459, 124, "center")

		label(text.items, 335, 53, 465)
		box(335, 79, 465, 30, panel.focus == "query")
		label(panel.query == "" and text.search or panel.query, 345, 84, 445)
		if #panel.matches == 0 then label(text.empty, 345, 123, 445) end
		local atlas = assets.items
		local atlas_width, atlas_height = atlas:getDimensions()
		local frame_width, frame_height = atlas_width / 10, atlas_height / 28
		local icon_scale = 28 / math.max(frame_width, frame_height)
		local id_x = 563
		item_icon_quad = item_icon_quad or lg.newQuad(0, 0, frame_width, frame_height, atlas_width, atlas_height)
		for i = 1, rows_visible do
			local index = panel.top + i - 1
			local item = panel.matches[index]
			if not item then break end
			local row_y = list_y + (i - 1) * row_step
			box(list_x, row_y, row_width, row_height, index == panel.index)
			if item.frame then
				item_icon_quad:setViewport(item.frame.x * frame_width, item.frame.y * frame_height,
					frame_width, frame_height, atlas_width, atlas_height)
				lg.setColor(1, 1, 1, 1)
				lg.draw(atlas, item_icon_quad, 358, row_y + row_height / 2, 0, icon_scale, icon_scale,
					frame_width / 2, frame_height / 2)
			end
			label(item.name, 380, row_y + 6, 178)
			label(item.key, id_x, row_y + 6, list_x + row_width - id_x - 6, "right")
		end
		local thumb_y, thumb_height = scrollbar_thumb()
		if thumb_y then
			box(scrollbar_x, list_y, scrollbar_width, list_height)
			if panel.scroll_offset then
				lg.setColor(0.66, 0.69, 0.86)
			else
				lg.setColor(0.48, 0.51, 0.68)
			end
			lg.rectangle("fill", scrollbar_x + 2, thumb_y, scrollbar_width - 4, thumb_height, 4, 4)
		end
		if is_shop then label(text.shop_only, 335, 423, 465) end
		box(674, 453, 126, 31)
		label(text.add, 674, 459, 126, "center")
		label(panel.status or "", 335, 457, 328)
		lg.pop()
	end

	local watermark = "debug mode activated"
	local badge_width = menu_font:getWidth(watermark) + 20
	lg.setColor(0.20, 0.06, 0.03, 0.95)
	lg.rectangle("fill", w - badge_width - 12, 12, badge_width, 29, 4, 4)
	label(watermark, w - badge_width - 12, 17, badge_width, "center")
	lg.pop()
end

local function key_matches(key, scancode)
	local bound = keybinds:get(action_id)
	return key == bound or (bound == "`" and scancode == "grave")
end

local function edit_field(text)
	local field = panel.focus
	if field == "amount" then
		local existing = panel.replace_amount and "" or panel.amount
		if text:match("^%d+$") and #existing + #text <= 14 then
			panel.amount = existing .. text
			panel.replace_amount = false
		end
	elseif #panel.query + #text <= 100 then
		panel.query = panel.query .. text
		search_items()
	end
end

local load = love.load
function love.load(...)
	if load then load(...) end
	local keyboard_down = love.keyboard.isDown
	function love.keyboard.isDown(key, ...)
		-- The stock profiler consumes this key even in a release build.
		if key == "`" and select("#", ...) == 0 then return false end
		return keyboard_down(key, ...)
	end

	local draw, update = love.draw, love.update
	function love.draw(...)
		draw(...)
		draw_overlay()
	end
	function love.update(dt)
		if not panel.state then return update(dt) end
		if panel.scroll_offset then
			if love.mouse.isDown(1) then
				local scale, _, top = metrics_for_panel()
				drag_scrollbar((love.mouse.getY() - top) / scale)
			else
				panel.scroll_offset = nil
			end
		end
	end

	local pressed, textinput = love.keypressed, love.textinput
	function love.keypressed(key, scancode, repeated)
		if panel.state then
			if key == "escape" or (not repeated and key_matches(key, scancode)) then
				close()
			elseif key == "tab" then
				panel.focus = panel.focus == "amount" and "query" or "amount"
			elseif key == "up" or key == "down" then
				local step = key == "up" and -1 or 1
				if panel.focus == "query" then
					choose_item(panel.index + step)
				else
					select_action((panel.row + step - 1) % #actions + 1)
				end
			elseif key == "backspace" then
				local field = panel.focus
				if field == "amount" and panel.replace_amount then
					panel.amount = ""
					panel.replace_amount = false
				else
					local offset = utf8.offset(panel[field], -1)
					if offset then panel[field] = panel[field]:sub(1, offset - 1) end
					if field == "query" then search_items() end
				end
			elseif keyboard_down("lctrl", "rctrl") and key == "a" then
				panel[panel.focus] = ""
				if panel.focus == "query" then search_items() end
			elseif key == "return" or key == "kpenter" then
				if panel.focus == "query" then grant_item() else apply_action() end
			end
			return
		end
		local state = not keyboard_down("lctrl", "rctrl") and key_matches(key, scancode) and run()
		if state then
			if not repeated then open(state) end
			return
		end
		return pressed(key, scancode, repeated)
	end
	function love.textinput(text)
		if panel.state then
			if text ~= "`" then edit_field(text) end
		elseif textinput then
			textinput(text)
		end
	end

	local mousepressed, wheelmoved = love.mousepressed, love.wheelmoved
	function love.mousepressed(x, y, button, ...)
		if not panel.state then return mousepressed(x, y, button, ...) end
		if button ~= 1 then return end
		panel.scroll_offset = nil
		local scale, left, top = metrics_for_panel()
		x, y = (x - left) / scale, (y - top) / scale
		if x >= 674 and x < 800 and y >= 11 and y < 40 then
			close()
		elseif x >= 20 and x < 314 and y >= 54 and y < 426 then
			select_action(math.floor((y - 54) / 31) + 1)
		elseif x >= 20 and x < 184 and y >= 453 and y < 484 then
			panel.focus = "amount"
			panel.replace_amount = true
		elseif x >= 190 and x < 314 and y >= 453 and y < 484 then
			apply_action()
		elseif x >= 335 and x < 800 and y >= 79 and y < 109 then
			panel.focus = "query"
		elseif x >= list_x and x < list_x + row_width and y >= list_y and y < list_y + list_height then
			panel.focus = "query"
			choose_item(panel.top + math.floor((y - list_y) / row_step))
		elseif x >= scrollbar_x and x < list_x + list_width and y >= list_y and y < list_y + list_height then
			local thumb_y, thumb_height = scrollbar_thumb()
			if thumb_y then
				panel.focus = "query"
				panel.scroll_offset = y >= thumb_y and y < thumb_y + thumb_height and (y - thumb_y) or thumb_height / 2
				drag_scrollbar(y)
			end
		elseif x >= 674 and x < 800 and y >= 453 and y < 484 then
			grant_item()
		end
	end
	function love.wheelmoved(x, y)
		if not panel.state then return wheelmoved(x, y) end
		if y == 0 then return end
		panel.focus = "query"
		choose_item(panel.index + (y < 0 and 1 or -1))
	end
	local gamepadpressed = love.gamepadpressed
	function love.gamepadpressed(joystick, button)
		if not panel.state then return gamepadpressed(joystick, button) end
		if button == "b" then close() end
	end
end

print("Dice Have No Eyes Debug Menu active for " .. tostring(BUILD_ID))
return mode
