-- 只判断候选版本是否满足清单里的直接声明，不求解依赖树。无法确定时返回 nil。
local function matches(term, latest, cargo)
  local op, value = term:match "^([~^=<>]*)([%d.xX*]+)$"
  if not value then return end
  local parts = vim.split(value, ".", { plain = true })
  if #parts > 3 then return end
  for _, part in ipairs(parts) do
    if not part:match "^%d+$" and not part:match "^[xX*]$" then return end
  end

  -- Cargo 的裸版本等价于 ^，显式通配符仍用通配范围。npm 的完整裸版本是精确匹配。
  local wildcard = value:find "[xX*]"
  if cargo and op == "" and not wildcard then op = "^" end
  if op == "^" or op == "~" then
    local range = vim.version.range(op .. value)
    if range then return range:has(latest) end
    return
  end
  local range = vim.version.range(value)
  if not range then return end
  if op == "" or op == "=" then return range:has(latest) end
  if op == "<" then return latest < range.from end
  if op == ">=" then return latest >= range.from end
  -- >1.2 从 1.3.0 开始，<=1.2 包含整个 1.2.x。
  local above = latest > range.from and not range:has(latest)
  if op == ">" then return above end
  if op == "<=" then return not above end
end

local python = {
  ["pyproject.toml"] = true,
  ["requirements.txt"] = true,
  ["constraints.txt"] = true,
  Pipfile = true,
}

local function satisfies(file, prefix, candidate)
  if not candidate:match "^%d+%.%d+%.%d+$" then return end
  local cargo = file == "Cargo.toml"
  local spec = prefix:match [=[["']([^"']+)$]=]
  if file == "pnpm-workspace.yaml" then
    spec = prefix:match ":%s+([^:'\"]+)$" or spec
  elseif python[file] then
    -- PEP 440 的精确固定；其他 Python 写法不套用 SemVer。
    local pinned = (spec or prefix):match "==%s*(%d+%.%d+%.%d+)%s*$"
    if pinned then return pinned == candidate end
    return
  elseif file ~= "package.json" and not cargo then
    return
  end
  if not spec then return end
  local latest = vim.version.parse(candidate)
  spec = spec:gsub("([<>~=^])%s+", "%1")
  if cargo then spec = spec:gsub(",", " ") end
  local allowed = false
  for _, branch in ipairs(vim.split(spec, "||", { plain = true })) do
    if not branch:find "%S" then return end
    if not cargo then branch = branch:gsub("^%s*(%S+)%s+%-%s+(%S+)%s*$", ">=%1 <=%2") end
    local all = true
    for term in branch:gmatch "%S+" do
      local ok = matches(term, latest, cargo)
      if ok == nil then return end
      all = all and ok
    end
    allowed = allowed or all
  end
  return allowed
end

return satisfies
