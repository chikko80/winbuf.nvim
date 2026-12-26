-- winbuf.nvim — per-window buffer tabs rendered in the winbar

local M = {}

M.config = {}

M.separator_presets = {
  thin         = { "▎", "" },
  thick        = { "▌", "" },
  slant        = { "", "" },
  padded_slant = { " ", " " },
  slope        = { "", "" },
  round        = { "", "" },
}

local defaults = {
  style = "thin",
  separator_style = nil,
  indicator = { style = "bar", icon = nil },
  icons = { enabled = true },
  close_icon = "󰅖",
  modified_icon = "●",
  no_name = "[No Name]",
  hide_single = false,
  gap = false,
  show_close_icon = true,
  padding = 1,
  max_name_length = 18,
  diagnostics = false,
  diagnostics_indicator = nil,
  show_buffer_ordinal = false,
  truncate_names = true,
  fill_hl = nil,
  resolve_modified = nil,
  eligible = nil,
  highlights = {}, -- defaults come from the colorscheme, see highlights.lua
}

function M.get_separators()
  local sep = M.config.separator_style
  if sep then
    if type(sep) == "table" then return sep[1] or "", sep[2] or "" end
    if type(sep) == "string" and M.separator_presets[sep] then
      local p = M.separator_presets[sep]
      return p[1], p[2]
    end
  end
  local p = M.separator_presets[M.config.style or "thin"]
  if p then return p[1], p[2] end
  return "▎", ""
end

function M.setup(opts)
  opts = opts or {}

  -- Only validate the stuff that would produce confusing errors
  vim.validate({
    separator_style = { opts.separator_style, { "string", "table" }, true },
    diagnostics = { opts.diagnostics, { "boolean", "string" }, true },
    resolve_modified = { opts.resolve_modified, "function", true },
    eligible = { opts.eligible, "function", true },
    gap = { opts.gap, "boolean", true },
  })

  assert(opts.buf_delete == nil,
    "winbuf: buf_delete has ambiguous cancellation semantics; use resolve_modified returning save/discard/cancel")
  M.config = vim.tbl_deep_extend("force", defaults, opts)

  require("winbuf.highlights").setup(M.config.highlights)
  require("winbuf.tracker").setup()
  require("winbuf.session").setup()
  require("winbuf.render").setup()
  require("winbuf.commands").setup()
end

-- Public API

function M.close_buf(buf, force)
  return require("winbuf.actions").close_buf(buf, force)
end

function M.close_split(force)
  return require("winbuf.actions").close_split(force)
end

function M.move_buf(direction)
  return require("winbuf.actions").move_buf(direction)
end

function M.cycle(offset)
  return require("winbuf.actions").cycle(offset)
end

function M.remove_buf_from_win(win, buf)
  require("winbuf.tracker").remove_buf_from_win(win, buf)
end

function M.refresh()
  require("winbuf.render").refresh_all()
end

return M
