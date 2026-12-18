local M = { name = "lemminx" }

---@param self schema_companion.Adapter
---@return table[]
local function configured(self)
  local rules = vim.tbl_get(self:get_client().settings, "xml", "fileAssociations") or {}

  return vim.tbl_filter(function(rule)
    return not vim.tbl_contains(self.overrides, rule)
  end, rules)
end

---@param self schema_companion.Adapter
---@param bufnr number
---@param rule? table
---@return boolean
local function update(self, bufnr, rule)
  local client = self:get_client()
  local rules = configured(self)
  self.overrides[bufnr] = rule
  local settings = vim.deepcopy(client.settings)
  settings.xml = settings.xml or {}
  settings.xml.fileAssociations = vim.list_extend(vim.tbl_values(self.overrides), rules)
  client.settings = settings

  return client:notify("workspace/didChangeConfiguration", { settings = settings })
end

---@param bufnr number
---@param schemas schema_companion.Schema[]
---@return boolean
function M:on_update_schemas(bufnr, schemas)
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" then
    require("schema-companion.log").warn("Cannot bind an exact XML association for %s", path)
    return false
  end

  local pattern = vim.fs.normalize(path, { expand_env = false }):gsub("([%[%]{}*?])", "\\%1")

  return update(self, bufnr, { pattern = pattern, systemId = schemas[1].uri })
end

---@param bufnr number
function M:release(bufnr)
  if self.overrides[bufnr] then
    update(self, bufnr)
  end
end

---@return schema_companion.Schema[]
function M:get_schemas_from_lsp()
  local schemas = {}
  for _, rule in ipairs(configured(self)) do
    if rule.systemId and not rule.systemId:find("${", 1, true) then
      table.insert(schemas, { uri = rule.systemId })
    end
  end

  return schemas
end

M.setup = require("schema-companion.adapters.metatable").new(M)

return M
