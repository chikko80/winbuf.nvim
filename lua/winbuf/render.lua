-- Winbar rendering engine

local M = {}
local api = vim.api
local winbuf = nil -- lazy-loaded below
local tracker = nil

local click_cache = {}
local owned = {}
local top = {} -- window -> its row, shown in the tabline (config.gap)

local function get_diagnostics(buf)
  if not api.nvim_buf_is_valid(buf) then
    return { error = 0, warning = 0 }
  end
  local counts = { error = 0, warning = 0 }
  for _, d in ipairs(vim.diagnostic.get(buf)) do
    if d.severity == vim.diagnostic.severity.ERROR then
      counts.error = counts.error + 1
    elseif d.severity == vim.diagnostic.severity.WARN then
      counts.warning = counts.warning + 1
    end
  end
  return counts
end

-- Multibyte-safe truncation
local function truncate(name, max_len)
  if not max_len or max_len <= 0 then return name end
  if vim.fn.strcharlen(name) <= max_len then return name end
  if max_len <= 1 then return vim.fn.strcharpart(name, 0, max_len) end
  return vim.fn.strcharpart(name, 0, max_len - 1) .. "…"
end

local function escape_pct(s)
  return s:gsub("%%", "%%%%")
end

local function pad(n)
  return n > 0 and string.rep(" ", n) or ""
end

---@return string[] one winbar string per file, for a plugin that draws the row itself
function M.tabs(win)
  -- Lazy-init module refs on first render
  if not winbuf then winbuf = require("winbuf") end
  if not tracker then tracker = require("winbuf.tracker") end

  local config = winbuf.config
  local cur_buf = api.nvim_win_get_buf(win)
  local bufs = tracker.get_win_bufs(win)

  -- Filter out stale/unlisted buffers at render time (cheap, and keeps display clean)
  bufs = vim.tbl_filter(function(b)
    return api.nvim_buf_is_valid(b) and vim.bo[b].buflisted
  end, bufs)

  if #bufs == 0 then return {} end
  if config.hide_single and #bufs <= 1 then return {} end

  local left_sep, right_sep = winbuf.get_separators()
  local padding_str = pad(config.padding or 1)
  local max_name = config.max_name_length or 18
  local show_close = config.show_close_icon ~= false
  local show_ordinal = config.show_buffer_ordinal or false
  local do_truncate = config.truncate_names ~= false
  local diag_enabled = config.diagnostics and config.diagnostics ~= false
  local indicator = config.indicator and config.indicator.style or "bar"

  local has_devicons, devicons = false, nil
  if config.icons and config.icons.enabled then
    has_devicons, devicons = pcall(require, "nvim-web-devicons")
  end

  local parts = {}

  for idx, buf in ipairs(bufs) do
    local raw_name = vim.b[buf].winbuf_name or vim.fn.fnamemodify(api.nvim_buf_get_name(buf), ":t")
    if raw_name == "" then raw_name = config.no_name end

    local display = raw_name
    if do_truncate then display = truncate(raw_name, max_name) end
    display = escape_pct(display)

    local active = buf == cur_buf
    local modified = vim.bo[buf].modified

    local hl = active and "%#WinBufActive#" or "%#WinBufInactive#"
    local sep_hl = active and "%#WinBufActiveSep#" or "%#WinBufInactiveSep#"
    local close_hl = active and "%#WinBufActiveClose#" or "%#WinBufInactiveClose#"
    local mod_hl = active and "%#WinBufActiveModified#" or "%#WinBufInactiveModified#"

    local content = {}

    if show_ordinal then
      table.insert(content, tostring(idx) .. " ")
    end

    -- File icon — use raw_name so the extension lookup is correct
    if has_devicons then
      local icon, icon_hl = devicons.get_icon(raw_name)
      if icon then
        if active and icon_hl then
          table.insert(content, "%#" .. icon_hl .. "#" .. icon .. " " .. hl)
        else
          table.insert(content, icon .. " ")
        end
      end
    end

    table.insert(content, display)

    if modified then
      table.insert(content, " " .. mod_hl .. config.modified_icon .. hl)
    end

    -- Diagnostics badges
    if diag_enabled then
      local counts = get_diagnostics(buf)
      local total = counts.error + counts.warning
      local diag_text = ""

      if total > 0 and config.diagnostics_indicator then
        local level = counts.error > 0 and "error" or "warning"
        diag_text = config.diagnostics_indicator(total, level, counts)
      elseif total > 0 then
        if counts.error > 0 then
          local dhl = active and "%#WinBufActiveDiagError#" or "%#WinBufInactiveDiagError#"
          diag_text = diag_text .. " " .. dhl .. " " .. counts.error .. hl
        end
        if counts.warning > 0 then
          local dhl = active and "%#WinBufActiveDiagWarn#" or "%#WinBufInactiveDiagWarn#"
          diag_text = diag_text .. " " .. dhl .. " " .. counts.warning .. hl
        end
      end

      if diag_text ~= "" then
        table.insert(content, diag_text)
      end
    end

    -- Close button
    local close_btn = ""
    if show_close then
      local click_fn = string.format("%%@v:lua.require'winbuf.render'.close_click_%d_%d@", win, buf)
      close_btn = " " .. close_hl .. click_fn .. config.close_icon .. "%X" .. hl
    end

    -- Tab body click handler
    local click = string.format("%%@v:lua.require'winbuf.render'.switch_click_%d_%d@", win, buf)

    local tab_content = table.concat(content, "")
    local tab

    if indicator == "underline" and active then
      local ul = "%#WinBufActiveUnderline#"
      tab = sep_hl .. left_sep
        .. ul .. click .. padding_str .. tab_content .. close_btn .. padding_str .. "%X"
        .. sep_hl .. right_sep
    else
      tab = sep_hl .. left_sep
        .. hl .. click .. padding_str .. tab_content .. close_btn .. padding_str .. "%X"
        .. sep_hl .. right_sep
    end

    table.insert(parts, tab)
  end

  return parts
end

function M.render(win)
  local parts = M.tabs(win)
  return #parts > 0 and table.concat(parts) .. "%#WinBufFill#" or ""
end

local function at_top(win)
  return api.nvim_win_is_valid(win) and api.nvim_win_get_config(win).relative == ""
    and api.nvim_win_get_tabpage(win) == api.nvim_get_current_tabpage() and api.nvim_win_get_position(win)[1] == 1
end

---With `gap`: shows the row of a window at the top in nvim's own top line, so that its winbar is free.
---Also for a plugin that draws the row itself. It gets the room up to the next window that has a row there.
---@param text string? nil: it has none
---@return boolean whether it is shown there
function M.put_on_top(win, text)
  if not require("winbuf").config.gap or not at_top(win) then
    text = nil
  end
  if top[win] ~= text then
    top[win] = text
    vim.schedule(vim.cmd.redrawtabline) -- not while drawing
  end
  return text ~= nil
end

---'tabline' with `gap`
function M.tabline()
  local wins = vim.tbl_filter(function(win)
    return at_top(win) and vim.wo[win].winbar ~= ""
  end, vim.tbl_keys(top))
  local function col(win)
    return win and api.nvim_win_get_position(win)[2] or vim.o.columns
  end
  table.sort(wins, function(a, b)
    return col(a) < col(b)
  end)
  local out = { "%#Normal#", pad(col(wins[1])) }
  for i, win in ipairs(wins) do
    local room = col(wins[i + 1]) - col(win)
    local text, width = top[win], api.nvim_eval_statusline(top[win], { maxwidth = 10000 }).width
    if width > room then -- cut; nvim hides a group that has only text and colors, so it gets a space
      text, width = "%." .. room .. "(" .. text .. "%{' '}%)", room
    end
    vim.list_extend(out, { text, "%#WinBufFill#", pad(room - width) })
  end
  return table.concat(out)
end

function M.eval_win(win)
  local text = require("winbuf.tracker").eligible(win) and M.render(win) or ""
  return M.put_on_top(win, text ~= "" and text or nil) and " " or text
end

function M.refresh_all()
  for win in pairs(owned) do
    if not api.nvim_win_is_valid(win) then
      owned[win] = nil
    end
  end
  for win in pairs(top) do
    if not api.nvim_win_is_valid(win) then
      top[win] = nil
    end
  end
  for _, win in ipairs(api.nvim_list_wins()) do
    local value = vim.wo[win].winbar
    local owner = owned[win]
    -- b:winbuf_own_row: a plugin's buffer that takes part, but has its row elsewhere
    if require("winbuf.tracker").eligible(win) and not vim.b[api.nvim_win_get_buf(win)].winbuf_own_row then
      local inherited = value:find("v:lua.require'winbuf.render'.eval_win", 1, true)
      if not owner and (value == "" or inherited) then
        owner = { previous = "", written = "" }
        owned[win] = owner
      end
      if owner and (value == "" or value == owner.written or inherited) then
        owner.written = "%{%v:lua.require'winbuf.render'.eval_win(" .. win .. ")%}"
        vim.wo[win].winbar = owner.written
      end
    elseif owner then
      if value == owner.written then
        vim.wo[win].winbar = owner.previous
      end
      owned[win] = nil
      M.put_on_top(win, nil)
    elseif value:find("v:lua.require'winbuf.render'.eval_win", 1, true) then
      -- A special split may inherit our expression. Remove only our own bar.
      vim.wo[win].winbar = ""
    end
  end
  for key in pairs(click_cache) do
    local win, buf = key:match("_click_(%d+)_(%d+)$")
    if not api.nvim_win_is_valid(tonumber(win)) or not api.nvim_buf_is_valid(tonumber(buf)) then
      click_cache[key] = nil
    end
  end
end

function M.prune_click_cache(buf)
  for key in pairs(click_cache) do
    if key:match("_(%d+)$") == tostring(buf) then
      click_cache[key] = nil
    end
  end
end

function M.setup()
  if require("winbuf").config.gap then
    vim.o.showtabline, vim.o.tabline = 2, "%!v:lua.require'winbuf.render'.tabline()"
  end
  M.refresh_all()
end

setmetatable(M, {
  __index = function(_, key)
    if click_cache[key] then
      return click_cache[key]
    end
    local kind, win, buf = key:match("^(%a+)_click_(%d+)_(%d+)$")
    if not kind then
      return
    end
    win, buf = tonumber(win), tonumber(buf)
    local fn = function(_, _, button)
      local actions = require("winbuf.actions")
      if kind == "close" and button == "l" or button == "m" then
        actions.close_buf(buf, false, win)
      elseif kind == "switch" and button == "l" then
        actions.select(buf, win)
      end
    end
    click_cache[key] = fn
    return fn
  end,
})
return M
