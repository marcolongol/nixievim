-- Everything a picker needs, without knowing any picker.
local M = {}

---@class worktree-picker.Worktree
---@field path string
---@field folder string
---@field name string branch, or short commit when detached
---@field detached boolean
---@field current? boolean
---@field status? table<string, integer> counts by symbol name, nil until loaded

M.symbols = {
  current = "●",
  clean = "✓",
  staged = "+",
  modified = "!",
  untracked = "?",
  deleted = "✘",
  renamed = "»",
  conflicted = "󰞇",
  ahead = "⇡",
  behind = "⇣",
}

-- Display order and highlight of the counts
local counts = {
  { "staged", "DiagnosticHint" },
  { "modified", "DiagnosticWarn" },
  { "untracked", "NonText" },
  { "deleted", "Removed" },
  { "renamed", "Special" },
  { "conflicted", "DiagnosticError" },
  { "ahead", "Special" },
  { "behind", "Special" },
}

local max_name_width = 40

---@param output string of `git worktree list --porcelain`
---@return worktree-picker.Worktree[]
function M.parse_worktrees(output)
  local worktrees = {}
  for _, entry in ipairs(vim.split(output, "\n\n", { trimempty = true })) do
    if not entry:find("\nbare") then
      local path = entry:match("^worktree ([^\n]+)")
      local branch = entry:match("\nbranch refs/heads/([^\n]+)")
      table.insert(worktrees, {
        path = path,
        folder = vim.fs.basename(path),
        name = branch or entry:match("\nHEAD (%x%x%x%x%x%x%x)"),
        detached = not branch,
      })
    end
  end
  return worktrees
end

---@param output string of `git status --porcelain=v2 --branch`
---@return table<string, integer>
function M.parse_status(output)
  local status = {}
  local function add(name, count)
    status[name] = (status[name] or 0) + (count or 1)
  end
  for line in output:gmatch("[^\n]+") do
    local kind, index, tree = line:match("^([12u?]) (.)(.?)")
    if kind == "?" then
      add("untracked")
    elseif kind == "u" then
      add("conflicted")
    elseif kind then
      if index:find("[MAT]") then add("staged") end
      if tree:find("[MAT]") then add("modified") end
      if index == "D" or tree == "D" then add("deleted") end
      if kind == "2" then add("renamed") end
    elseif line:find("^# branch%.ab") then
      local ahead, behind = line:match("%+(%d+) %-(%d+)")
      if ahead ~= "0" then add("ahead", tonumber(ahead)) end
      if behind ~= "0" then add("behind", tonumber(behind)) end
    end
  end
  return status
end

---@return worktree-picker.Worktree[]? worktrees nil outside a git repository
function M.list()
  local out = vim.system({ "git", "worktree", "list", "--porcelain" }, { text = true }):wait()
  if out.code ~= 0 then
    return
  end
  local root = vim.fs.root(vim.fn.getcwd(), ".git")
  return vim.tbl_filter(function(worktree)
    worktree.current = worktree.path == root
    -- Prunable worktrees have no folder
    return vim.fn.isdirectory(worktree.path) == 1
  end, M.parse_worktrees(out.stdout))
end

--- Fills in `status` on each worktree, all at the same time.
---@param worktrees worktree-picker.Worktree[]
---@param on_update fun() called on the main loop after each one
function M.load_statuses(worktrees, on_update)
  for _, worktree in ipairs(worktrees) do
    vim.system(
      -- No locks, someone may be committing in that worktree
      { "git", "--no-optional-locks", "status", "--porcelain=v2", "--branch" },
      { cwd = worktree.path, text = true },
      vim.schedule_wrap(function(out)
        if out.code == 0 then
          worktree.status = M.parse_status(out.stdout)
          on_update()
        end
      end)
    )
  end
end

---@param worktree worktree-picker.Worktree
---@param worktrees worktree-picker.Worktree[] all rows, to align the columns
---@return { [1]: string, [2]: string }[] row text and highlight group pairs
function M.row(worktree, worktrees)
  local function column(key, max)
    local text, width = worktree[key], 0
    for _, other in ipairs(worktrees) do
      width = math.max(width, vim.api.nvim_strwidth(other[key]))
    end
    width = math.min(width, max or width)
    if vim.api.nvim_strwidth(text) > width then
      text = vim.fn.strcharpart(text, 0, width - 1) .. "…"
    end
    return text .. (" "):rep(width - vim.api.nvim_strwidth(text))
  end

  local marker = M.symbols.current
  local row = {
    { (worktree.current and marker or (" "):rep(vim.api.nvim_strwidth(marker))) .. " ", "Number" },
    { column("name", max_name_width), worktree.detached and "DiagnosticWarn" or "Title" },
    { "  " .. column("folder") .. " ", "NonText" },
  }
  if worktree.status and vim.tbl_isempty(worktree.status) then
    table.insert(row, { " " .. M.symbols.clean, "Conceal" })
  end
  for _, count in ipairs(counts) do
    local name, hl = unpack(count)
    local n = worktree.status and worktree.status[name]
    if n then
      table.insert(row, { " " .. M.symbols[name] .. n, hl })
    end
  end
  return row
end

---@param worktree worktree-picker.Worktree
---@param worktrees worktree-picker.Worktree[]
function M.switch(worktree, worktrees)
  vim.api.nvim_set_current_dir(worktree.path)
  local unsaved, failed = require("worktree-picker.buffers").follow(worktree.path, worktrees)
  -- Diffview would follow the current buffer, which may have stayed in the old worktree
  local has_diffview, diffview = pcall(require, "diffview.config")
  if has_diffview then
    diffview.get_config().default_args.DiffviewOpen = { "-C." }
  end
  local message = "Now in " .. vim.fn.fnamemodify(worktree.path, ":~")
  if unsaved > 0 then
    message = ("%s, %d unsaved %s stayed behind"):format(message, unsaved, unsaved == 1 and "file" or "files")
  end
  if #failed > 0 then
    message = ("%s, failed to open there: %s"):format(message, table.concat(failed, ", "))
  end
  vim.notify(message)
end

return M
