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

-- Set when git starts Neovim, e.g. for a commit message, and they would apply to every worktree
local repo_variables = {
  "GIT_DIR",
  "GIT_WORK_TREE",
  "GIT_IMPLICIT_WORK_TREE",
  "GIT_COMMON_DIR",
  "GIT_INDEX_FILE",
  "GIT_OBJECT_DIRECTORY",
  "GIT_ALTERNATE_OBJECT_DIRECTORIES",
  "GIT_PREFIX",
}

---@param args string[]
---@param cwd? string
---@param on_exit? fun(out: vim.SystemCompleted)
---@return vim.SystemObj? process nil when git or the folder is missing
local function git(args, cwd, on_exit)
  local env = vim.fn.environ()
  for _, name in ipairs(repo_variables) do
    env[name] = nil
  end
  local opts = { cwd = cwd, env = env, clear_env = true, text = true }
  local ok, process = pcall(vim.system, vim.list_extend({ "git" }, args), opts, on_exit)
  return ok and process or nil
end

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

---@param git_dir string
---@return string? folder
local function configured_folder(git_dir)
  local process = git({ "--git-dir=" .. git_dir, "config", "core.worktree" })
  local folder = process and vim.trim(process:wait().stdout) or ""
  if folder ~= "" then
    return vim.uv.fs_realpath(vim.startswith(folder, "/") and folder or vim.fs.joinpath(git_dir, folder))
  end
end

---@return worktree-picker.Worktree[]? worktrees
---@return string? problem why there are none
function M.list()
  local process = git({ "worktree", "list", "--porcelain" })
  if not process then
    return nil, "worktree-picker: git is not installed"
  end
  local out = process:wait()
  if out.code ~= 0 then
    return nil, "Not in a git repository"
  end
  local worktrees = M.parse_worktrees(out.stdout)

  process = git({ "rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir", "--show-toplevel" })
  local git_dir, common_dir, root = unpack(vim.split(process and process:wait().stdout or "", "\n"))
  -- For the main worktree of a submodule or a --separate-git-dir repo, git lists the git directory
  if worktrees[1] and root and root ~= "" and git_dir == common_dir then
    worktrees[1].path = root
  end
  return vim.tbl_filter(function(worktree)
    worktree.current = worktree.path == root
    -- Prunable worktrees have no folder
    if vim.fn.isdirectory(worktree.path) == 0 then
      return false
    end
    if not worktree.current and not vim.uv.fs_stat(worktree.path .. "/.git") then
      worktree.path = configured_folder(worktree.path)
    end
    worktree.folder = worktree.path and vim.fs.basename(worktree.path)
    return worktree.path ~= nil
  end, worktrees)
end

--- Fills in `status` on each worktree, all at the same time.
---@param worktrees worktree-picker.Worktree[]
---@param on_update fun() called on the main loop after each one
function M.load_statuses(worktrees, on_update)
  for _, worktree in ipairs(worktrees) do
    git(
      -- No locks, someone may be committing in that worktree
      { "--no-optional-locks", "status", "--porcelain=v2", "--branch" },
      worktree.path,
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
  if not pcall(vim.api.nvim_set_current_dir, worktree.path) then
    return vim.notify("worktree-picker: can't open " .. worktree.path, vim.log.levels.ERROR)
  end
  local buffers = require("worktree-picker.buffers")
  buffers.follow_directories(worktree.path, worktrees)
  local unsaved, failed = buffers.follow(worktree.path, worktrees)
  -- Diffview would follow the current buffer, which may have stayed in the old worktree
  local has_diffview, diffview = pcall(require, "diffview.config")
  if has_diffview then
    local args = diffview.get_config().default_args
    local has_path = vim.iter(args.DiffviewOpen):any(function(arg)
      return vim.startswith(arg, "-C")
    end)
    if not has_path then
      args.DiffviewOpen = vim.list_extend({ "-C." }, args.DiffviewOpen)
    end
  end
  local message = "Now in " .. vim.fn.fnamemodify(worktree.path, ":~")
  if unsaved > 0 then
    message = ("%s, %d unsaved %s stayed behind"):format(message, unsaved, unsaved == 1 and "file" or "files")
  end
  if #failed > 0 then
    local files, errors = {}, {}
    for _, failure in ipairs(failed) do
      table.insert(files, failure.file)
      if not vim.list_contains(errors, failure.error) then
        table.insert(errors, failure.error)
      end
    end
    message = ("%s, failed to open there: %s\n%s"):format(message, table.concat(files, ", "), table.concat(errors, "\n"))
  end
  vim.notify(message)
end

return M
