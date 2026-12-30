-- Run by `nix flake check`. It commits to a temporary repo, so it needs git and an identity.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
vim.cmd.runtime("plugin/worktree-picker.lua")

local core = require("worktree-picker.core")

local function eq(expected, actual, what)
  if not vim.deep_equal(expected, actual) then
    error(("%s\nexpected: %s\nactual:   %s"):format(what, vim.inspect(expected), vim.inspect(actual)), 2)
  end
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

function tests.real_repo()
  local tmp = vim.uv.fs_realpath(vim.fn.tempname():match("(.*)/"))
  local repo, linked = tmp .. "/repo", tmp .. "/linked tree"
  local function git(...)
    local out = vim.system({ "git", ... }, { text = true }):wait()
    assert(out.code == 0, out.stderr)
  end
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

  vim.cmd.lcd(tmp)
  core.switch(linked)
  eq(linked, vim.fn.getcwd(), "window cwd")
  eq(linked, vim.fn.getcwd(-1, -1), "global cwd")
  eq("Now in " .. vim.fn.fnamemodify(linked, ":~"), notes[2], "notification")
  eq({ false, true }, vim.tbl_map(function(w) return w.current end, core.list()), "current after the switch")
end

local failed = 0
for name, test in vim.spairs(tests) do
  local ok, err = xpcall(test, debug.traceback)
  print((ok and "ok    " or "FAIL  ") .. name .. (ok and "" or "\n" .. err))
  failed = failed + (ok and 0 or 1)
end
os.exit(failed == 0 and 0 or 1)
