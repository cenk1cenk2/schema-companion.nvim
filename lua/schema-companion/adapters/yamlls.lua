local yaml = require("schema-companion.adapters.yaml")
local lsp = require("schema-companion.lsp")
local utils = require("schema-companion.utils")
local M = {
  name = "yamlls",
  settings_path = { "yaml" },
  on_update_schemas = yaml.on_update_schemas,
  release = yaml.release,
  observe = lsp.observe,
}

---@param config vim.lsp.ClientConfig
---@return vim.lsp.ClientConfig
function M:on_setup_client(config)
  local result = yaml.on_setup_client(self, config)
  result.on_init = utils.add_hook_after(config.on_init, function(client)
    client:notify("yaml/supportSchemaSelection", { {} })
    return true
  end)

  local method = "yaml/schema/store/initialized"
  result.handlers = vim.tbl_extend("force", config.handlers or {}, {
    [method] = utils.add_hook_after(vim.tbl_get(config, "handlers", method), function(_, _, req)
      lsp.on_store_initialized(req.client_id)
    end),
  })

  return result
end

local function parse(result, override)
  local schemas = {}
  for _, schema in ipairs(result) do
    if schema.uri and not schema.uri:find("/schema%-companion/%x+%.json$") then
      table.insert(schemas, schema)
    elseif schema.uri and override and override.wrapper == schema.uri then
      vim.list_extend(schemas, override.schemas)
    end
  end

  return schemas
end

---@param bufnr number
---@return schema_companion.Schema[]
function M:get_schemas_from_lsp(bufnr)
  return parse(lsp.request_sync(self:get_client(), "yaml/get/all/jsonSchemas", { vim.uri.from_buf(bufnr) }, bufnr) or {})
end

---@param bufnr number
---@param callback? fun(schemas: schema_companion.Schema[])
---@return schema_companion.Schema[]?
function M:match_schema_from_lsp(bufnr, callback)
  return lsp.status(self:get_client(), "yaml/get/jsonSchema", { vim.uri.from_buf(bufnr) }, bufnr, function(result)
    return parse(result, self.overrides[bufnr])
  end, callback)
end

M.setup = require("schema-companion.adapters.metatable").new(M)

return M
