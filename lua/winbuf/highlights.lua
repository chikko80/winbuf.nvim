local M = {}
local api = vim.api

local hl_config = {}

local groups = {
  { "WinBufActive",            "active" },
  { "WinBufActiveSep",         "active_sep" },
  { "WinBufInactive",          "inactive" },
  { "WinBufInactiveSep",       "inactive_sep" },
  { "WinBufActiveClose",       "active_close" },
  { "WinBufInactiveClose",     "inactive_close" },
  { "WinBufActiveModified",    "active_modified" },
  { "WinBufInactiveModified",  "inactive_modified" },
  { "WinBufActiveDiagError",   "active_diag_error" },
  { "WinBufActiveDiagWarn",    "active_diag_warn" },
  { "WinBufInactiveDiagError", "inactive_diag_error" },
  { "WinBufInactiveDiagWarn",  "inactive_diag_warn" },
  { "WinBufFill",              "fill" },
  { "WinBufActiveUnderline",   "active_underline" },
}

-- Active file like the text, the others like comments
local function theme()
  local function get(name)
    return api.nvim_get_hl(0, { name = name, link = false })
  end
  local normal, line = get("Normal"), get("TabLineFill")
  local muted, accent = get("Comment").fg, get("Function").fg
  local err, warn = get("DiagnosticError").fg, get("DiagnosticWarn").fg
  local on, off = normal.bg, line.bg
  return {
    active              = { fg = normal.fg, bg = on, bold = true },
    active_sep          = { fg = accent, bg = on },
    inactive            = { fg = muted, bg = off },
    inactive_sep        = { fg = get("WinSeparator").fg, bg = off },
    active_close        = { fg = muted, bg = on },
    inactive_close      = { fg = muted, bg = off },
    active_modified     = { fg = warn, bg = on },
    inactive_modified   = { fg = warn, bg = off },
    active_diag_error   = { fg = err, bg = on, bold = true },
    active_diag_warn    = { fg = warn, bg = on },
    inactive_diag_error = { fg = err, bg = off },
    inactive_diag_warn  = { fg = warn, bg = off },
    fill                = { bg = off },
    active_underline    = { fg = normal.fg, bg = on, sp = accent, underline = true },
  }
end

local function apply()
  local config = vim.tbl_extend("force", theme(), hl_config)
  for _, def in ipairs(groups) do
    local hl = config[def[2]]
    api.nvim_set_hl(0, def[1], type(hl) == "string" and { link = hl } or hl)
  end
end

function M.setup(hl)
  hl_config = hl
  apply()

  api.nvim_create_autocmd("ColorScheme", {
    group = api.nvim_create_augroup("WinBufHighlights", { clear = true }),
    callback = apply,
  })

  -- Some themes apply colors on a deferred schedule. Reapply once more
  -- after the event loop settles to make sure we win.
  vim.schedule(apply)
end

return M
