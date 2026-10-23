-- Run from the config root: nvim --headless -u NONE -i NONE -n -l tests/notebook.lua
assert(vim.fn.executable "jupytext" == 1, "jupytext is required")
dofile "lua/polish.lua"

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local path = dir .. "/test.ipynb"
local notebook = {
  nbformat = 4,
  nbformat_minor = 5,
  metadata = {
    kernelspec = { display_name = "Python 3", language = "python", name = "python3" },
    custom = "keep notebook metadata",
  },
  cells = {
    {
      cell_type = "code",
      id = "test-cell",
      execution_count = 7,
      metadata = { custom = "keep cell metadata" },
      source = { "print(42)" },
      outputs = { { output_type = "stream", name = "stdout", text = { "42\n" } } },
    },
  },
}

local function read_notebook() return vim.json.decode(table.concat(vim.fn.readfile(path), "\n")) end

local notify = vim.notify
local env_path = vim.env.PATH
local notifications = {}
vim.notify = function(message) table.insert(notifications, message) end

local ok, err = pcall(function()
  vim.fn.writefile({ vim.json.encode(notebook) }, path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  assert(vim.bo.filetype == "python")
  vim.api.nvim_buf_set_lines(0, -1, -1, false, { "# edited in Neovim" })
  vim.cmd.write()
  local result = read_notebook()
  assert(vim.deep_equal(result.cells[1].outputs, notebook.cells[1].outputs), "outputs were lost")
  assert(result.cells[1].execution_count == 7, "execution count was lost")
  assert(result.metadata.custom == notebook.metadata.custom, "notebook metadata was lost")
  assert(result.cells[1].metadata.custom == notebook.cells[1].metadata.custom, "cell metadata was lost")
  assert(table.concat(result.cells[1].source):find("# edited in Neovim", 1, true), "edit was not saved")
  assert(not vim.bo.modified)

  local saved = vim.fn.readfile(path)
  vim.api.nvim_buf_set_lines(0, -1, -1, false, { "# unsaved" })
  vim.env.PATH = ""
  vim.cmd.write()
  vim.env.PATH = env_path
  assert(vim.bo.modified, "failed save cleared the modified flag")
  assert(vim.deep_equal(vim.fn.readfile(path), saved), "failed save changed the file")

  vim.cmd "bwipeout!"
  vim.fn.writefile({ "invalid notebook JSON" }, path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  assert(vim.b.jupytext_read_failed, "failed read was not recorded")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "print('must not overwrite original')" })
  vim.cmd.write()
  assert(vim.deep_equal(vim.fn.readfile(path), { "invalid notebook JSON" }), "failed read allowed overwrite")
  assert(notifications[#notifications] == "jupytext: refusing to overwrite a notebook that failed to load")

  vim.cmd "bwipeout!"
  vim.fn.delete(path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "# %%", "print(1)" })
  vim.cmd.write()
  assert(table.concat(read_notebook().cells[1].source):find("print(1)", 1, true), "new notebook was not saved")
  assert(not vim.bo.modified)
end)

vim.env.PATH = env_path
vim.notify = notify
vim.cmd "bwipeout!"
-- The notebook file is retained on failure for diagnosis.
if ok then
  vim.fn.delete(path)
  vim.fn.delete(dir, "d")
end
assert(ok, err)
print "PASS: notebook round-trip, failed save/read protection, and new notebook"
