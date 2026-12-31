-- Run by `nix flake check`, with no picker installed. It commits to a temporary repo, so it needs git and an identity.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
vim.cmd.runtime("plugin/worktree-picker.lua")

local core = require("worktree-picker.core")

local function eq(expected, actual, what)
  if not vim.deep_equal(expected, actual) then
    error(("%s\nexpected: %s\nactual:   %s"):format(what, vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

local function git(...)
  local out = vim.system({ "git", ... }, { text = true }):wait()
  assert(out.code == 0, out.stderr)
end

--- A repo with a committed file and a linked worktree
local function make_repo(name)
  local tmp = vim.uv.fs_realpath(vim.fn.tempname():match("(.*)/")) .. "/" .. name
  local repo, linked = tmp .. "/repo", tmp .. "/linked"
  git("init", "-q", "-b", "main", repo)
  vim.fn.writefile({ "one" }, repo .. "/file")
  git("-C", repo, "add", "file")
  git("-C", repo, "commit", "-q", "-m", "init")
  git("-C", repo, "worktree", "add", "-q", "-b", "linked", linked)
  return repo, linked, tmp
end

local function paths(worktrees)
  return vim.tbl_map(function(worktree)
    return worktree.path
  end, worktrees)
end

--- Calls fn and returns what it notified
local function notifications(fn)
  local notify, notes = vim.notify, {}
  vim.notify = function(message)
    table.insert(notes, message)
  end
  local ok, err = pcall(fn)
  vim.notify = notify
  assert(ok, err)
  return notes
end

local function load_statuses(worktrees, count)
  local updates = 0
  core.load_statuses(worktrees, function()
    updates = updates + 1
  end)
  vim.wait(5000, function() return updates == count end)
  -- Also catches one update too many
  vim.wait(200, function() return updates > count end)
  eq(count, updates, "status updates")
end

local tests = {}

function tests.core_does_not_need_a_picker()
  assert(not pcall(require, "snacks"), "snacks must not be available here")
  assert(package.loaded["worktree-picker.core"])
  eq(2, vim.fn.exists(":WorktreePicker"), "command")
end

function tests.parse_status()
  local function v2(xy)
    return "1 " .. xy .. " N... 100644 100644 100644 aaa bbb some file"
  end
  for _, case in ipairs({
    { "", {} },
    { "# branch.oid abc\n# branch.head main", {} },
    { "# branch.ab +0 -0", {} },
    { "# branch.ab +12 -0", { ahead = 12 } },
    { "# branch.ab +0 -3", { behind = 3 } },
    { "# branch.ab +2 -17", { ahead = 2, behind = 17 } },
    { v2("M."), { staged = 1 } },
    { v2("A."), { staged = 1 } },
    { v2(".M"), { modified = 1 } },
    { v2("MM"), { staged = 1, modified = 1 } },
    { v2("D."), { deleted = 1 } },
    { v2(".D"), { deleted = 1 } },
    { "2 R. N... 100644 100644 100644 aaa bbb R100 new\told", { renamed = 1 } },
    { "2 RM N... 100644 100644 100644 aaa bbb R100 new\told", { renamed = 1, modified = 1 } },
    { "u UU N... 100644 100644 100644 100644 aaa bbb ccc file", { conflicted = 1 } },
    { "? x\n? two words", { untracked = 2 } },
  }) do
    eq(case[2], core.parse_status(case[1]), case[1])
  end
end

function tests.parse_worktrees()
  local output = table.concat({
    "worktree /repo.git\nbare",
    "worktree /repo/with space\nHEAD 1234567890\nbranch refs/heads/feat/a",
    "worktree /repo/detached\nHEAD abcdef0123\ndetached",
    "worktree /repo/gone\nHEAD 1234567890\nbranch refs/heads/gone\nprunable gitdir file points to non-existent location",
  }, "\n\n") .. "\n\n"
  eq({
    { path = "/repo/with space", folder = "with space", name = "feat/a", detached = false },
    { path = "/repo/detached", folder = "detached", name = "abcdef0", detached = true },
    { path = "/repo/gone", folder = "gone", name = "gone", detached = false },
  }, core.parse_worktrees(output), "worktrees")
end

function tests.row()
  local function text(worktree, all)
    return table.concat(vim.tbl_map(function(chunk)
      return chunk[1]
    end, core.row(worktree, all)))
  end
  local a = { name = "main", folder = "repo", current = true, status = {} }
  local b = {
    name = ("x"):rep(50),
    folder = "b",
    status = { staged = 1, modified = 2, untracked = 3, deleted = 4, renamed = 5, conflicted = 6, ahead = 7, behind = 8 },
  }
  eq("● main" .. (" "):rep(36) .. "  repo  ✓", text(a, { a, b }), "clean row")
  eq("  " .. ("x"):rep(39) .. "…  b     +1 !2 ?3 ✘4 »5 󰞇6 ⇡7 ⇣8", text(b, { a, b }), "full row")
  b.status = nil
  eq("  " .. ("x"):rep(39) .. "…  b    ", text(b, { a, b }), "row while loading")
end

function tests.setup_changes_symbols()
  local before = core.symbols
  require("worktree-picker").setup()
  eq(before, core.symbols, "defaults")
  require("worktree-picker").setup({ symbols = { staged = "S" } })
  eq("S", core.symbols.staged, "changed")
  eq(before.modified, core.symbols.modified, "kept")
  core.symbols = before
end

function tests.open_files_follow()
  local follow = require("worktree-picker.buffers").follow
  local tmp = vim.uv.fs_realpath(vim.fn.tempname():match("(.*)/")) .. "/follow"
  local main, nested, similar = tmp .. "/repo", tmp .. "/repo/.claude/worktrees/x", tmp .. "/repo-2"
  local worktrees = { { path = main }, { path = nested } }
  local lines = vim.tbl_map(tostring, vim.fn.range(1, 100))
  for _, root in ipairs({ main, nested, similar }) do
    vim.fn.mkdir(root .. "/dir", "p")
    for _, file in ipairs({ "split.lua", "dir/hidden", "unsaved", "diffed", "fixed", "special" }) do
      vim.fn.writefile(lines, root .. "/" .. file)
    end
  end
  vim.fn.writefile(lines, main .. "/only-main")
  vim.fn.writefile(lines, main .. "/shorter")
  vim.fn.writefile({ "1", "2" }, nested .. "/shorter")
  vim.uv.fs_symlink(main, tmp .. "/link")

  local function listed()
    local names = {}
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].buflisted then
        table.insert(names, vim.api.nvim_buf_get_name(buf):sub(#tmp + 2))
      end
    end
    table.sort(names)
    return names
  end
  local function shown(win)
    return vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)):sub(#tmp + 2)
  end
  local function view(win)
    return vim.api.nvim_win_call(win, vim.fn.winsaveview)
  end
  local function open(command, file, line)
    vim.cmd({ cmd = command, args = { file } })
    vim.api.nvim_win_set_cursor(0, { line or 1, 0 })
    return vim.api.nvim_get_current_win()
  end

  vim.o.lines, vim.o.columns = 60, 100
  vim.cmd("filetype on")
  open("edit", main .. "/dir/hidden")
  open("edit", main .. "/only-main")
  open("edit", similar .. "/split.lua")
  open("edit", main .. "/unsaved")
  local unsaved = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(unsaved, 0, -1, false, { "precious" })
  local top = open("edit", main .. "/split.lua", 50)
  local bottom = open("split", main .. "/split.lua", 90)
  local shorter = open("split", tmp .. "/link/shorter", 80)
  local fixed = open("split", main .. "/fixed")
  vim.wo[fixed].winfixbuf = true
  local tab = open("tabnew", main .. "/split.lua", 20)
  local diff = open("split", main .. "/diffed")
  vim.wo[diff].diff = true
  vim.cmd.new()
  vim.wo.diff = false -- inherited, and would keep the buffer here by itself
  vim.bo.buftype = "nofile"
  vim.api.nvim_buf_set_name(0, main .. "/special")
  vim.cmd.new()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unnamed" })
  vim.api.nvim_set_current_win(bottom)

  local before, views = listed(), { view(top), view(bottom), view(tab) }
  eq(1, follow(nested, worktrees), "unsaved count")

  local x = "repo/.claude/worktrees/x/"
  eq({
    "",
    "repo-2/split.lua",
    x .. "dir/hidden",
    x .. "shorter",
    x .. "split.lua",
    "repo/diffed",
    "repo/fixed",
    "repo/only-main",
    "repo/special",
    "repo/unsaved",
  }, listed(), "listed buffers, no duplicates")
  for _, win in ipairs({ top, bottom, tab }) do
    eq(x .. "split.lua", shown(win), "window follows")
  end
  eq(views, { view(top), view(bottom), view(tab) }, "cursor and scroll")
  eq(2, view(shorter).lnum, "clamped cursor")
  eq(bottom, vim.api.nvim_get_current_win(), "current window")
  eq("repo/diffed", shown(diff), "diff window")
  eq("repo/fixed", shown(fixed), "winfixbuf window")
  eq("lua", vim.bo[vim.api.nvim_win_get_buf(top)].filetype, "filetype")
  eq(false, vim.api.nvim_buf_is_loaded(vim.fn.bufnr(nested .. "/dir/hidden")), "hidden buffer loads lazily")
  eq({ "precious" }, vim.api.nvim_buf_get_lines(unsaved, 0, -1, false), "unsaved text")
  eq(true, vim.bo[unsaved].modified, "still unsaved")

  eq(0, follow(main, worktrees), "nothing unsaved outside the target")
  eq(before, listed(), "there and back")
  eq(views, { view(top), view(bottom), view(tab) }, "cursor and scroll after coming back")
  eq(bottom, vim.api.nvim_get_current_win(), "current window after coming back")

  vim.wo[fixed].winfixbuf = false
  vim.cmd("silent! %bwipeout! | silent! tabonly | silent! only")
end

function tests.a_file_that_fails_to_open_stays()
  local follow = require("worktree-picker.buffers").follow
  local tmp = vim.uv.fs_realpath(vim.fn.tempname():match("(.*)/")) .. "/swap"
  local worktrees = { { path = tmp .. "/a" }, { path = tmp .. "/b" } }
  for _, worktree in ipairs(worktrees) do
    vim.fn.mkdir(worktree.path, "p")
    for _, file in ipairs({ "1", "2", "3" }) do
      vim.fn.writefile({ "x", "y", "z" }, worktree.path .. "/" .. file)
    end
  end
  vim.o.directory, vim.o.updatecount, vim.o.swapfile = tmp, 200, true

  -- Killed like in a crash, so its swap file stays
  local crashed = vim.system({
    vim.v.progpath, "--clean", "--headless", "--cmd", "set directory=" .. tmp,
    tmp .. "/b/2", "+call setline(1, 'lost')", "+preserve",
  })
  assert(vim.wait(5000, function() return vim.uv.fs_stat(tmp .. "/2.swp") ~= nil end), "no swap file")
  crashed:kill("sigkill")
  crashed:wait()

  vim.cmd.edit(tmp .. "/a/1")
  vim.cmd.split(tmp .. "/a/2")
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  vim.cmd.split(tmp .. "/a/2")
  vim.cmd.split(tmp .. "/a/3")
  local unsaved, failed = follow(tmp .. "/b", worktrees)
  eq(0, unsaved, "unsaved")
  eq({ { file = "2", error = "Vim:E325: ATTENTION" } }, failed, "failed")

  local function names(list)
    return vim.tbl_map(function(buf)
      return vim.api.nvim_buf_get_name(buf):sub(#tmp + 2)
    end, list)
  end
  eq({ "b/3", "a/2", "a/2", "b/1" }, names(vim.tbl_map(vim.api.nvim_win_get_buf, vim.api.nvim_list_wins())), "windows")
  eq({ 3, 0 }, vim.api.nvim_win_get_cursor(vim.api.nvim_list_wins()[3]), "cursor in the restored window")
  local listed = names(vim.tbl_filter(function(buf) return vim.bo[buf].buflisted end, vim.api.nvim_list_bufs()))
  table.sort(listed)
  eq({ "a/2", "b/1", "b/3" }, listed, "listed buffers")
  vim.o.swapfile = false

  local autocmd = vim.api.nvim_create_autocmd("BufWinEnter", {
    pattern = tmp .. "/a/*",
    callback = function()
      error("broken plugin")
    end,
  })
  local notes = notifications(function()
    core.switch(worktrees[1], worktrees)
  end)
  vim.api.nvim_del_autocmd(autocmd)
  local lines = vim.split(notes[1], "\n")
  eq(2, #lines, "one line per different error\n" .. notes[1])
  assert(lines[1]:find(", failed to open there: 1, 3$"), lines[1])
  assert(lines[2]:find("run.lua:%d+: broken plugin$"), lines[2])
  assert(not lines[2]:find("buffers.lua", 1, true), lines[2])
  vim.cmd("silent! %bwipeout! | silent! only")
end

function tests.chooses_a_picker()
  local plugin = require("worktree-picker")
  local list, notify, opened, notes = core.list, vim.notify, {}, {}
  core.list = function()
    return {}
  end
  vim.notify = function(message)
    table.insert(notes, message)
  end
  local function install(name, module)
    package.loaded[module] = {}
    package.loaded["worktree-picker." .. name] = {
      open = function()
        table.insert(opened, name)
      end,
    }
  end
  local function open(picker)
    opened, notes = {}, {}
    plugin.setup({ picker = picker })
    plugin.open()
    return opened[1] or notes[1]
  end

  eq("worktree-picker: install snacks.nvim, or telescope.nvim with plenary.nvim", open(), "none installed")
  eq("worktree-picker: snacks.nvim is not installed", open("snacks"), "snacks missing")
  install("telescope", "telescope.pickers")
  eq("telescope", open(), "fallback")
  eq("worktree-picker: snacks.nvim is not installed", open("snacks"), "no fallback for an explicit choice")
  install("snacks", "snacks")
  eq("snacks", open(), "default")
  eq("telescope", open("telescope"), "option")
  eq('worktree-picker: unknown picker "fzf", use "snacks" or "telescope"', open("fzf"), "unknown value")
  eq({ 0, 1 }, { #opened, #notes }, "one notification")

  plugin.setup()
  core.list, vim.notify = list, notify
  for _, module in ipairs({ "snacks", "worktree-picker.snacks", "telescope.pickers", "worktree-picker.telescope" }) do
    package.loaded[module] = nil
  end
end

function tests.real_repo()
  local tmp = vim.uv.fs_realpath(vim.fn.tempname():match("(.*)/"))
  local repo, linked = tmp .. "/repo", tmp .. "/linked tree"
  local notes = {}
  vim.notify = function(message)
    table.insert(notes, message)
  end

  vim.api.nvim_set_current_dir(tmp)
  require("worktree-picker").open()
  eq({ "Not in a git repository" }, notes, "outside a repo")

  git("init", "-q", "-b", "main", repo)
  vim.fn.mkdir(repo .. "/sub")
  vim.api.nvim_set_current_dir(repo .. "/sub")
  vim.fn.writefile({ "one" }, repo .. "/file")
  git("add", repo)
  git("commit", "-q", "-m", "init")
  git("worktree", "add", "-q", "-b", "feat/linked", linked)
  git("worktree", "add", "-q", "--detach", tmp .. "/gone")
  vim.fn.delete(tmp .. "/gone", "rf")
  vim.fn.writefile({ "two" }, linked .. "/file")
  vim.fn.writefile({ "new" }, linked .. "/untracked")

  local worktrees = assert(core.list())
  eq({ repo, linked }, vim.tbl_map(function(w) return w.path end, worktrees), "paths")
  eq({ true, false }, vim.tbl_map(function(w) return w.current end, worktrees), "current from a subdirectory")

  local updates = 0
  core.load_statuses(worktrees, function()
    updates = updates + 1
  end)
  vim.wait(5000, function() return updates == 2 end)
  eq({}, worktrees[1].status, "clean")
  eq({ modified = 1, untracked = 1 }, worktrees[2].status, "dirty")

  vim.cmd.edit(repo .. "/file")
  vim.cmd.lcd(tmp)
  core.switch(worktrees[2], worktrees)
  eq(linked .. "/file", vim.api.nvim_buf_get_name(0), "open file")
  eq(linked, vim.fn.getcwd(), "window cwd")
  eq(linked, vim.fn.getcwd(-1, -1), "global cwd")
  eq("Now in " .. vim.fn.fnamemodify(linked, ":~"), notes[2], "notification")
  eq({ false, true }, vim.tbl_map(function(w) return w.current end, core.list()), "current after the switch")

  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved" })
  core.switch(worktrees[1], worktrees)
  eq(linked .. "/file", vim.api.nvim_buf_get_name(0), "unsaved file stays")
  assert(notes[3]:find(", 1 unsaved file stayed behind$"), notes[3])
end

function tests.local_directories_follow()
  local repo, linked, tmp = make_repo("directories")
  vim.fn.mkdir(repo .. "/sub")
  vim.api.nvim_set_current_dir(repo)
  local worktrees, windows = assert(core.list()), {}
  local function open(name, command, own, tab)
    vim.cmd(command)
    if tab then vim.cmd.tcd(tab) end
    if own then vim.cmd.lcd(own) end
    windows[name] = vim.api.nvim_get_current_win()
  end
  open("lcd", "tabnew", repo .. "/sub")
  open("lcd outside", "new", tmp)
  open("tcd", "tabnew", nil, repo)
  open("tcd, lcd", "new", repo .. "/sub")
  -- On top, so :tcd runs in it
  open("tcd, lcd outside", "new", tmp)
  open("tcd outside", "tabnew", nil, tmp)
  open("current", "tabnew")
  local current_tab = vim.api.nvim_get_current_tabpage()

  notifications(function()
    core.switch({ path = linked }, worktrees)
  end)
  local actual = {}
  for name, win in pairs(windows) do
    local tab = vim.api.nvim_tabpage_get_number(vim.api.nvim_win_get_tabpage(win))
    actual[name] = vim.fn.getcwd(vim.api.nvim_win_get_number(win), tab)
  end
  eq({
    lcd = linked,
    ["lcd outside"] = tmp,
    tcd = linked,
    ["tcd, lcd outside"] = tmp,
    ["tcd, lcd"] = linked,
    ["tcd outside"] = tmp,
    current = linked,
  }, actual, "directories")
  eq(linked, vim.fn.getcwd(-1, vim.api.nvim_tabpage_get_number(vim.api.nvim_win_get_tabpage(windows.tcd))), "tab")
  eq({ windows.current, current_tab }, { vim.api.nvim_get_current_win(), vim.api.nvim_get_current_tabpage() }, "current")
  eq({ linked, linked }, { vim.fn.getcwd(-1, -1), vim.uv.cwd() }, "global directory")
  vim.cmd("silent! tabonly | silent! only | silent! %bwipeout!")
end

function tests.git_directory_outside_the_worktree()
  local repo, _, tmp = make_repo("outside")
  local super, sub, linked = tmp .. "/super", tmp .. "/super/sub", tmp .. "/sub-linked"
  git("init", "-q", super)
  git("-C", super, "-c", "protocol.file.allow=always", "submodule", "--quiet", "add", repo, "sub")
  git("-C", sub, "worktree", "add", "-q", "-b", "sub-linked", linked)
  for _, dir in ipairs({ sub, linked }) do
    vim.api.nvim_set_current_dir(dir)
    local worktrees = assert(core.list())
    eq({ sub, linked }, paths(worktrees), "submodule, from " .. dir)
    eq({ dir == sub, dir == linked }, { worktrees[1].current, worktrees[2].current }, "current, from " .. dir)
    eq("sub", worktrees[1].folder, "folder")
  end

  local separate, separate_linked = tmp .. "/separate", tmp .. "/separate-linked"
  git("clone", "-q", "--separate-git-dir", tmp .. "/separate.git", repo, separate)
  git("-C", separate, "worktree", "add", "-q", "-b", "x", separate_linked)
  vim.api.nvim_set_current_dir(separate)
  eq({ separate, separate_linked }, paths(core.list()), "separate git dir")
  vim.api.nvim_set_current_dir(separate_linked)
  eq({ separate_linked }, paths(core.list()), "main worktree can't be known from here")
end

function tests.keeps_diffview_arguments()
  local repo, linked = make_repo("diffview")
  vim.api.nvim_set_current_dir(repo)
  local worktrees = assert(core.list())
  local config = { default_args = {} }
  package.loaded["diffview.config"] = {
    get_config = function()
      return config
    end,
  }
  for _, case in ipairs({
    { {}, { "-C." } },
    { { "--imply-local" }, { "-C.", "--imply-local" } },
    { { "-C/elsewhere" }, { "-C/elsewhere" } },
  }) do
    config.default_args.DiffviewOpen = case[1]
    notifications(function()
      core.switch({ path = linked }, worktrees)
      core.switch({ path = repo }, worktrees)
    end)
    eq(case[2], config.default_args.DiffviewOpen, "arguments")
  end
  package.loaded["diffview.config"] = nil
end

function tests.ignores_the_repo_git_runs_for()
  local repo, linked = make_repo("environment")
  local other = make_repo("environment-other")
  vim.api.nvim_set_current_dir(repo)
  vim.env.GIT_DIR, vim.env.GIT_INDEX_FILE = other .. "/.git", other .. "/missing-index"
  local worktrees = assert(core.list())
  local ok, err = pcall(load_statuses, worktrees, 2)
  vim.env.GIT_DIR, vim.env.GIT_INDEX_FILE = nil, nil
  assert(ok, err)
  eq({ repo, linked }, paths(worktrees), "paths")
  eq({ {}, {} }, { worktrees[1].status, worktrees[2].status }, "both clean")
end

function tests.missing_folders_and_git()
  local repo, linked, tmp = make_repo("missing")
  vim.api.nvim_set_current_dir(repo)
  local worktrees = assert(core.list())
  vim.fn.delete(linked, "rf")
  local not_a_repo = { path = tmp }
  local rows = { worktrees[2], not_a_repo, worktrees[1] }
  load_statuses(rows, 1)
  eq({ nil, nil, {} }, { rows[1].status, rows[2].status, rows[3].status }, "only the last has a status")
  local notes = notifications(function()
    core.switch(worktrees[2], worktrees)
  end)
  eq({ "worktree-picker: can't open " .. linked }, notes, "removed worktree")
  eq(repo, vim.fn.getcwd(), "cwd")

  local path = vim.env.PATH
  vim.env.PATH = "/nonexistent"
  notes = notifications(function()
    require("worktree-picker").open()
  end)
  vim.env.PATH = path
  eq({ "worktree-picker: git is not installed" }, notes, "no git")
end

function tests.buffers_are_not_lost()
  local follow = require("worktree-picker.buffers").follow
  local tmp = vim.uv.fs_realpath(vim.fn.tempname():match("(.*)/")) .. "/lost"
  local a, b = tmp .. "/a", tmp .. "/b"
  local worktrees = { { path = a }, { path = b } }
  for _, dir in ipairs({ a, b, a .. "/dir", b .. "/dir" }) do
    vim.fn.mkdir(dir, "p")
  end
  for _, file in ipairs({ "wiped", "deleted", "dir/deleted", "changed" }) do
    vim.fn.writefile({ "a" }, a .. "/" .. file)
    vim.fn.writefile({ "b" }, b .. "/" .. file)
  end
  vim.fn.writefile({ "shared" }, a .. "/shared")
  vim.uv.fs_symlink(a .. "/shared", b .. "/shared")
  local function open(file)
    vim.cmd.edit(a .. "/" .. file)
    return vim.api.nvim_get_current_buf()
  end

  open("wiped")
  vim.bo.bufhidden = "wipe"
  eq({ 0, {} }, { follow(b, worktrees) }, "bufhidden=wipe is no failure")
  eq(b .. "/wiped", vim.api.nvim_buf_get_name(0), "bufhidden=wipe follows")
  vim.cmd("%bwipeout!")

  local deleted, in_folder = open("deleted"), open("dir/deleted")
  vim.fn.delete(a .. "/deleted")
  vim.fn.delete(a .. "/dir", "rf")
  eq({ 2, {} }, { follow(b, worktrees) }, "files deleted from disk count as unsaved")
  for _, buf in ipairs({ deleted, in_folder }) do
    eq({ "a" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false), "text of a deleted file")
  end
  vim.cmd("%bwipeout!")

  local shared = open("shared")
  eq({ 0, {} }, { follow(b, worktrees) }, "link to the same file")
  eq({ true, shared }, { vim.bo[shared].buflisted, vim.api.nvim_get_current_buf() }, "the buffer stays")
  vim.cmd("%bwipeout!")

  local changed = open("changed")
  vim.api.nvim_create_autocmd("BufLeave", {
    buffer = changed,
    callback = function()
      vim.api.nvim_buf_set_lines(changed, 0, -1, false, { "changed on leave" })
    end,
  })
  follow(b, worktrees)
  eq({ "changed on leave" }, vim.api.nvim_buf_get_lines(changed, 0, -1, false), "text changed while leaving")
  vim.cmd("%bwipeout!")
end

local failed = 0
for name, test in vim.spairs(tests) do
  local ok, err = xpcall(test, debug.traceback)
  print((ok and "ok    " or "FAIL  ") .. name .. (ok and "" or "\n" .. err))
  failed = failed + (ok and 0 or 1)
end
os.exit(failed == 0 and 0 or 1)
