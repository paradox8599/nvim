-- 插入模式使用原生补全。Ctrl-N/P 选择候选，Tab 和 Shift-Tab 沿用内置片段跳转。
local map = require "lib.map"
local menu = require "ui.completion"

-- 单个候选也显示菜单，不预选或自动插入。使用模糊匹配，选中后显示文档。
vim.opt.completeopt = { "menuone", "noselect", "fuzzy", "popup" }
-- 不在底部重复提示匹配数量。
vim.opt.shortmess:append "c"

-- 单词补全只查当前文件、其他窗口和已加载的缓冲区，避免输入时读取磁盘。
vim.opt.complete = { ".", "w", "b" }
vim.opt.autocompletedelay = 60

-- 没有支持补全的语言服务时自动提示单词，跳过搜索框等特殊缓冲区。
local method = "textDocument/completion"
vim.api.nvim_create_autocmd("InsertEnter", {
  callback = function(event)
    local buf = event.buf
    if vim.bo[buf].buftype ~= "" then return end
    vim.bo[buf].autocomplete = #vim.lsp.get_clients { bufnr = buf, method = method } == 0
  end,
})

-- 保留服务器声明的触发字符（如 .），输入标识符时也自动请求候选。
local letters = vim.split("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_", "")
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(event)
    local buf = event.buf
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if not client or not client:supports_method(method, buf) then return end
    -- 服务可能在输入途中才就绪，关闭并行的单词补全，避免重复候选。
    vim.bo[buf].autocomplete = false
    local provider = client.server_capabilities.completionProvider
    if provider then
      provider.triggerCharacters = vim.list_extend(provider.triggerCharacters or {}, letters)
      vim.list.unique(provider.triggerCharacters)
    end
    -- 由原生 LSP 处理补全后的导入和片段，不让标点代替确认键。
    vim.lsp.completion.enable(true, client.id, buf, {
      autotrigger = true,
      commit_characters = false,
      -- 仅调整菜单里的类型图标，保留服务器返回的插入文本和文档。
      convert = menu.item,
    })
  end,
})

-- Ctrl-Y 确认所选项，未选中时接受首项。没有菜单时保留原生的复制上方字符。
map("i", "<C-y>", function()
  if vim.fn.pumvisible() == 1 and vim.fn.complete_info({ "selected" }).selected == -1 then
    return "<C-n><C-y>"
  end
  return "<C-y>"
end, "Accept selected or first completion", { expr = true })

-- 原生回车可能确认方向键选中的候选。先取消补全，保留手打内容再换行。
map(
  "i",
  "<CR>",
  function() return vim.fn.pumvisible() == 1 and "<C-e><CR>" or "<CR>" end,
  "Dismiss completion and insert newline",
  { expr = true }
)
