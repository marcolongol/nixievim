-- Makes open files follow a worktree switch.
local M = {}

--- Finds the worktree a file is in. The deepest one wins, as worktrees can be nested.
---@param file string
---@param roots table<string, true>
---@return string? root
---@return string? relative
local function locate(file, roots)
  -- Resolve the folder only: a symlink in the repo is itself the file to follow
  local folder = vim.uv.fs_realpath(vim.fs.dirname(file))
  if not folder then
    return
  end
  file = vim.fs.joinpath(folder, vim.fs.basename(file))
  for parent in vim.fs.parents(file) do
    if roots[parent] then
      return parent, file:sub(#parent + 2)
    end
  end
end

--- Moves every window from one buffer to another, or none if that fails.
---@param windows integer[]
---@param old integer
---@param new integer
local function show(windows, old, new)
  local views = {}
  local function set(win, buf)
    vim.api.nvim_win_call(win, function()
      views[win] = views[win] or vim.fn.winsaveview()
      vim.api.nvim_win_set_buf(win, buf)
      vim.fn.winrestview(views[win])
    end)
  end
  for _, win in ipairs(windows) do
    -- This loads the file, which can throw, e.g. when a crash left a swap file
    local ok, err = pcall(set, win, new)
    if not ok then
      for changed in pairs(views) do
        set(changed, old)
      end
      error(err, 0)
    end
  end
end

---@param old integer
---@param path string
local function replace(old, path)
  local shown = vim.fn.win_findbuf(old)
  local windows = vim.tbl_filter(function(win)
    -- A diff (Diffview, :diffthis) must keep comparing files of the same worktree
    return not (vim.wo[win].diff or vim.wo[win].winfixbuf)
  end, shown)
  if #shown > 0 and #windows == 0 then
    return
  end

  -- Hidden buffers are only added here, Neovim loads them when they are shown
  local new = vim.fn.bufadd(path)
  -- Neovim reuses the buffer when both paths are links to one file
  if new == old then
    return
  end
  local was_listed = vim.bo[new].buflisted
  vim.bo[new].buflisted = true
  local ok, err = pcall(show, windows, old, new)
  if not ok then
    if not was_listed then
      vim.cmd.bdelete(new)
    end
    error(err, 0)
  end
  if #windows == #shown then
    vim.cmd.bdelete(old)
  end
end

--- Replaces the open files of the other worktrees by the same files in the target.
---@param target string path of the worktree to move to
---@param worktrees worktree-picker.Worktree[]
---@return integer unsaved how many files stayed behind because of unsaved changes
---@return string[] failed files that stayed behind because the new one didn't open
function M.follow(target, worktrees)
  target = assert(vim.uv.fs_realpath(target))
  local roots = {}
  for _, worktree in ipairs(worktrees) do
    roots[vim.uv.fs_realpath(worktree.path) or worktree.path] = true
  end

  local unsaved, failed = 0, {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(buf)
    if name ~= "" and vim.bo[buf].buflisted and vim.bo[buf].buftype == "" then
      local root, relative = locate(name, roots)
      if root and root ~= target then
        local path = vim.fs.joinpath(target, relative)
        if vim.bo[buf].modified then
          unsaved = unsaved + 1
        elseif vim.fn.filereadable(path) == 1 then
          if not pcall(replace, buf, path) then
            table.insert(failed, relative)
          end
        end
      end
    end
  end
  return unsaved, failed
end

return M
