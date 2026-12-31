-- Run by `nix flake check` as `pickers.lua <snacks> <telescope> <plenary>`. Types into a real
-- Neovim for each picker, in a temporary repo, so it needs git and an identity.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local snacks, telescope, plenary = unpack(_G.arg)

local tmp = vim.uv.fs_realpath(vim.fn.tempname():match("(.*)/"))
local repo = tmp .. "/repo"
local function git(...)
  local out = vim.system({ "git", ... }, { text = true }):wait()
  assert(out.code == 0, out.stderr)
end
git("init", "-q", "-b", "main", repo)
vim.fn.writefile({ "one" }, repo .. "/file")
git("-C", repo, "add", "file")
git("-C", repo, "commit", "-q", "-m", "init")
git("-C", repo, "worktree", "add", "-q", "-b", "feat/one", tmp .. "/first tree")
git("-C", repo, "worktree", "add", "-q", "-b", "feat/" .. ("x"):rep(50), tmp .. "/second")
vim.fn.writefile({ "new" }, tmp .. "/first tree/untracked")

local function test(name, plugins, command, selected, split_keys)
  local nvim = vim.fn.jobstart(
    { vim.v.progpath, "--clean", "--embed", "--cmd", "set rtp^=" .. table.concat(plugins, ","), "file" },
    { rpc = true, cwd = repo }
  )
  vim.rpcrequest(nvim, "nvim_ui_attach", 120, 40, {})
  local function lua(code)
    return vim.rpcrequest(nvim, "nvim_exec_lua", code, {})
  end
  local function input(keys)
    vim.rpcrequest(nvim, "nvim_input", keys)
  end
  local function screen()
    return lua([[
      local lines = {}
      for row = 1, vim.o.lines do
        local cells = {}
        for column = 1, vim.o.columns do
          cells[column] = vim.fn.screenstring(row, column)
        end
        lines[row] = table.concat(cells)
      end
      return table.concat(lines, "\n")
    ]])
  end
  local function wait(what, condition)
    if not vim.wait(5000, condition, 20) then
      error(("%s: %s\n%s\n%s"):format(name, what, screen(), lua("return vim.fn.execute('messages')")), 0)
    end
  end
  local function shows(text)
    return function()
      return screen():find(text, 1, true) ~= nil
    end
  end
  local function cwd()
    return lua("return vim.fn.getcwd(-1, -1)")
  end

  -- Hold the statuses back, to see that they don't disturb typing and selecting
  lua([[
    local core = require("worktree-picker.core")
    local load = core.load_statuses
    core.load_statuses = function(...)
      local args = { ... }
      _G.load_statuses = function() load(unpack(args)) end
    end
  ]])
  input(command .. "<CR>")
  wait("rows without status", shows("feat/one"))
  wait("long branch is cut", shows("feat/" .. ("x"):rep(34) .. "…  second"))
  assert(not screen():find("✓"), "statuses are held back")

  input("feat")
  wait("filtered", function()
    return not screen():find("main  ", 1, true)
  end)
  local first = lua(selected)
  input("<Down>")
  wait("selection moves", function()
    return lua(selected) ~= first
  end)
  local second = lua(selected)
  lua("load_statuses()")
  wait("status of a dirty worktree", shows("first tree  ?1"))
  wait("status of a clean worktree", shows("second      ✓"))
  assert(shows("feat ")(), "typed text is kept")
  assert(lua(selected) == second, "selection is kept")

  input("<CR>")
  wait("switches", function()
    return cwd() == second
  end)
  wait("open file follows", function()
    return lua("return vim.api.nvim_buf_get_name(0)") == second .. "/file"
  end)

  input("<Esc>" .. command .. "<CR>")
  wait("opens again", shows("feat/one"))
  input("<Esc><Esc><Esc>")
  wait("closes", function()
    return not screen():find("feat/one", 1, true)
  end)
  assert(cwd() == second, "cancel changes nothing")

  -- They would open the folder itself
  for i, key in ipairs(split_keys) do
    local folder = i % 2 == 1 and "repo" or "first tree"
    local target = tmp .. "/" .. folder
    input(command .. "<CR>")
    wait("opens before " .. key, shows("feat/one"))
    input((folder:gsub(" ", "<Space>")))
    wait("selects " .. folder, function()
      return lua(selected) == target
    end)
    input(key)
    wait(key .. " switches", function()
      return cwd() == target and lua("return vim.api.nvim_buf_get_name(0)") == target .. "/file"
    end)
    assert(lua("return #vim.api.nvim_list_wins()") == 1, key .. " opens no window")
    input("<Esc>")
  end
  vim.fn.jobstop(nvim)
  print("ok    " .. name)
end

local telescope_split_keys = { "<C-x>", "<C-v>", "<C-t>" }
local telescope_selected = "return (require('telescope.actions.state').get_selected_entry() or {}).path"
test("snacks", { root, snacks }, ":WorktreePicker", "return ((Snacks.picker.get()[1] or { current = function() end }):current() or {}).file", { "<C-s>", "<C-v>", "<C-t>" })
test("telescope, as the only one installed", { root, telescope, plenary }, ":WorktreePicker", telescope_selected, telescope_split_keys)
test("telescope extension", { root, telescope, plenary, snacks }, ":Telescope worktree_picker", telescope_selected, telescope_split_keys)
