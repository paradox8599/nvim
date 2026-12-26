-- nvim -u NONE -i NONE -n --headless -l tests/markdown.lua
local api, fn = vim.api, vim.fn
local root = fn.getcwd()
vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:append(root .. "/after")
vim.cmd "filetype plugin on"
vim.opt.linebreak = true
vim.opt.breakindentopt = "shift:1"
local fold = true
api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function() require("languages.markdown_windows").setup(fold) end,
})

local function windows()
  vim.cmd "edit split.md"
  local buf = api.nvim_get_current_buf()
  local other = api.nvim_get_current_win()
  vim.cmd.split()
  local win = api.nvim_get_current_win()
  local function change(ft)
    vim.cmd "edit other.txt"
    vim.wo[0][0].foldmethod = "marker"
    api.nvim_set_current_win(other)
    vim.bo.filetype = ft
    assert(vim.wo[win][0].foldmethod == "marker")
    api.nvim_set_current_win(win)
    vim.cmd.buffer(buf)
  end
  change "text"
  for _, id in ipairs { win, other } do
    local w = vim.wo[id][0]
    assert(w.linebreak and w.breakindentopt == "shift:1")
    assert(w.foldmethod == "manual" and w.foldlevel == 0 and w.foldexpr == "0")
  end
  change "markdown"
  for _, id in ipairs { win, other } do
    local w = vim.wo[id][0]
    assert(not w.linebreak and w.breakindentopt == "shift:1,list:-1")
    assert(w.foldmethod == "expr" and w.foldlevel == 99)
  end
  vim.wo[0][0].foldlevel = 2
  vim.cmd "edit other.txt"
  vim.cmd.buffer(buf)
  assert(vim.wo[0][0].foldlevel == 2)
  fold = false
  change "markdown"
  assert(vim.wo[0][0].foldmethod == "manual" and not vim.wo[0][0].linebreak)
  change "text"
  assert(vim.wo[0][0].linebreak)
  vim.cmd.only()
  for _, enabled in ipairs { true, false } do
    fold = enabled
    vim.bo.filetype = "markdown"
    vim.cmd.split()
    vim.cmd "edit other.txt"
    vim.cmd.close()
    vim.bo.filetype = "text"
    vim.cmd.new()
    vim.cmd.buffer(buf)
    assert(vim.wo[0][0].linebreak and vim.wo[0][0].foldmethod == "manual")
    vim.cmd.close()
  end
  -- 其他类型也可以自行配置相同的折行选项。
  vim.wo[0][0].foldmethod = "marker"
  vim.opt_local.breakindentopt:append "list:-1"
  vim.opt_local.linebreak = false
  vim.cmd "edit other.txt"
  vim.cmd.buffer(buf)
  assert(not vim.wo[0][0].linebreak and vim.wo[0][0].foldmethod == "marker")
end

local function search()
  local opts
  local function pick(_, config) opts = config end
  package.loaded["plugins.snacks"] = { picker = { pick = pick } }
  require "plugins.search"
  assert(fn.writefile({ "# Original" }, "a{b}.md") == 0)
  vim.cmd "edit a{b}.md"
  local path = api.nvim_buf_get_name(0)
  fn.maparg("<leader>fs", "n", false, true).callback()
  assert(opts.finder()[1].text == "Original")
  vim.cmd "silent saveas copy.md"
  api.nvim_set_current_line "# Copy"
  local item = opts.finder()[1]
  assert(item.text == "Original" and item.file == path)
  item.idx = 1
  opts.confirm({ close = function() end }, item)
  assert(api.nvim_buf_get_name(0) == path)
  vim.cmd "bwipeout"
  vim.cmd "edit a{b}.md"
  api.nvim_set_current_line "# Unsaved"
  assert(opts.finder()[1].text == "Unsaved")
  assert(vim.uv.fs_rename("a{b}.md", "moved.md"))
  vim.cmd "file moved.md"
  assert(opts.finder()[1].text == "Unsaved")
  vim.cmd "bwipeout!"
  assert(opts.finder()[1].file == fn.fnamemodify("moved.md", ":p"))
end

local function anchors()
  local headings = require "languages.markdown_headings"
  local examples = {
    ["a _b_ c"] = "a-b-c",
    ["![](img.png) Example"] = "-example",
    ["[![Alt](img.png)](url) Example"] = "alt-example",
    ["a __b__ c"] = "a-b-c",
    ["a `_b_` c"] = "a-_b_-c",
    ["a_b_c"] = "a_b_c",
    ["中文，_测试_。"] = "中文测试",
    ["a <em>b</em> c"] = "a-b-c",
    ["A & B"] = "a--b",
  }
  for title, slug in pairs(examples) do
    local item = headings.anchors("# " .. title .. "\n")[1]
    assert(item.slug == slug, title .. " -> " .. item.slug)
  end
end

local dir = fn.tempname()
assert(fn.mkdir(dir) == 1)
vim.cmd.cd(dir)
local ok, err = xpcall(function()
  windows()
  search()
  anchors()
end, debug.traceback)
vim.cmd.cd(root)
fn.delete(dir, "rf")
assert(ok, err)
print "Markdown tests passed"
