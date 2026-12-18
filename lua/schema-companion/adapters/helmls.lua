local yaml = require("schema-companion.adapters.yaml")
local M = {
  name = "helmls",
  settings_path = { "helm-ls", "yamlls", "config" },
  on_setup_client = yaml.on_setup_client,
  on_update_schemas = yaml.on_update_schemas,
  release = yaml.release,
}

---@return schema_companion.Schema[]
function M:get_schemas_from_lsp()
  local configured = vim.tbl_get(self:get_client().settings, "helm-ls", "yamlls", "config", "schemas") or {}
  local schemas = {}
  for uri in pairs(configured) do
    if not self.applied or not self.applied[uri] or self.applied[uri].base then
      table.insert(schemas, { uri = uri })
    end
  end

  return schemas
end

M.setup = require("schema-companion.adapters.metatable").new(M)

return M
