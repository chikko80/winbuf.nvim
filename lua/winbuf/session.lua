-- Remembers which files each window has, for :mksession and :restart.
-- Sessions keep the variable when 'sessionoptions' contains "globals".
local M = {}
local api = vim.api
local T = require("winbuf.tracker")

local function windows()
  return vim.iter(api.nvim_list_tabpages()):map(T.windows):flatten():totable()
end

local function current_file(win)
  return api.nvim_buf_get_name(api.nvim_win_get_buf(win))
end

function M.save()
  local groups = {}
  for _, win in ipairs(windows()) do
    local files = vim.tbl_filter(function(name)
      return name ~= ""
    end, vim.tbl_map(api.nvim_buf_get_name, T.get_win_bufs(win)))
    if #files > 0 then
      groups[#groups + 1] = { current = current_file(win), files = files }
    end
  end
  vim.g.WinbufGroups = vim.json.encode(groups)
end

-- Windows come back in the same order, but some may be missing (sidebars,
-- closed tabs), so each one takes the next group that shows the same file.
function M.restore()
  local ok, groups = pcall(vim.json.decode, vim.g.WinbufGroups or "")
  if not ok or type(groups) ~= "table" then
    return
  end
  local by_name = {}
  for _, buf in ipairs(api.nvim_list_bufs()) do
    by_name[api.nvim_buf_get_name(buf)] = buf
  end
  local next_group = 1
  for _, win in ipairs(windows()) do
    for i = next_group, #groups do
      if groups[i].current == current_file(win) then
        local bufs = {}
        for _, name in ipairs(groups[i].files) do
          bufs[#bufs + 1] = by_name[name]
        end
        T.set_win_bufs(win, bufs)
        T.add_buf_to_win(win, api.nvim_win_get_buf(win))
        next_group = i + 1
        break
      end
    end
  end
  T.refresh()
end

function M.setup()
  api.nvim_create_autocmd("SessionLoadPost", {
    group = api.nvim_create_augroup("WinBufSession", { clear = true }),
    callback = M.restore,
  })
  M.restore() -- the session may have been loaded before this plugin
end

return M
