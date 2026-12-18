local M = { name = "lemminx" }

local function update(self)
  local client = self:get_client()
  local settings = vim.deepcopy(client.settings)
  settings.xml = settings.xml or {}
  local rules = vim.tbl_values(self.overrides)
  settings.xml.fileAssociations = vim.list_extend(rules, settings.xml.fileAssociations or {})

  return client:notify("workspace/didChangeConfiguration", { settings = settings })
end

function M:on_update_schemas(bufnr, schemas)
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" or path:find("[*?]") then
    require("schema-companion.log").warn("Cannot bind an exact XML association for %s", path)
    return false
  end

  self.overrides[bufnr] = { pattern = path, systemId = schemas[1].uri }
  return update(self)
end

function M:release(bufnr)
  if self.overrides[bufnr] then
    self.overrides[bufnr] = nil
    update(self)
  end
end

function M:get_schemas_from_lsp()
  local client = self:get_client()
  local schemas = {}
  for _, rule in ipairs(vim.tbl_get(client.settings, "xml", "fileAssociations") or {}) do
    if rule.systemId and not rule.systemId:find("${", 1, true) then
      table.insert(schemas, { uri = rule.systemId })
    end
  end

  return schemas
end

M.setup = require("schema-companion.adapters.metatable").new(M)

return M
