local M = {}

function M.match(bufnr, resolve)
  local documents = {}
  local current
  for _, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
    if line == "---" or line:find("^%-%-%-%s") then
      current = {}
      table.insert(documents, current)
      line = line:sub(4):gsub("^%s+", "")
    end
    if line:find("^%.%.%.%s*$") then
      current = nil
    elseif not line:find("^%s*$") and not line:find("^%s*#") and not line:find("^%%") then
      if not current then
        current = {}
        table.insert(documents, current)
      end
      local group, version = line:match([[^apiVersion:%s*["']?([%w.-]+)/?([%w.-]*)]])
      if group then
        current.group = group
        current.version = version ~= "" and version or nil
      end
      current.kind = line:match([[^kind:%s*["']?([%w.-]+)]]) or current.kind
    end
  end

  local schemas, resolved = {}, {}
  for index, resource in ipairs(documents) do
    if resource.group and resource.kind then
      local key = table.concat({ resource.group, resource.version or "", resource.kind }, "/")
      if resolved[key] == nil then
        resolved[key] = resolve(resource) or false
      end
      if resolved[key] then
        table.insert(schemas, vim.tbl_extend("force", resolved[key], { _document = index, _count = #documents }))
      end
    end
  end

  return schemas
end

return M
