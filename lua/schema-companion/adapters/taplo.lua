local M = { name = "taplo", persistent = true }
local lsp = require("schema-companion.lsp")

local function parse_schema(schema)
  local meta = type(schema.meta) == "table" and schema.meta or {}

  return { uri = schema.url, name = meta.name, description = meta.description or schema.description, source = meta.source }
end

---@param bufnr number
---@param schemas schema_companion.Schema[]
---@return boolean
function M:on_update_schemas(bufnr, schemas)
  local uri = vim.uri.from_buf(bufnr)

  return self:get_client():notify("taplo/associateSchema", { documentUri = uri, schemaUri = schemas[1].uri, rule = { url = uri } })
end

---@param bufnr number
---@return schema_companion.Schema[]
function M:get_schemas_from_lsp(bufnr)
  local response = lsp.request_sync(self:get_client(), "taplo/listSchemas", { documentUri = vim.uri.from_buf(bufnr) }, bufnr)

  return vim.tbl_map(parse_schema, response and response.schemas or {})
end

---@param bufnr number
---@param callback? fun(schemas: schema_companion.Schema[])
---@return schema_companion.Schema[]?
function M:match_schema_from_lsp(bufnr, callback)
  return lsp.status(self:get_client(), "taplo/associatedSchema", { documentUri = vim.uri.from_buf(bufnr) }, bufnr, function(response)
    return type(response.schema) == "table" and { parse_schema(response.schema) } or {}
  end, callback)
end

---@param config vim.lsp.ClientConfig
---@return vim.lsp.ClientConfig
function M:on_setup_client(config)
  local result = require("schema-companion.adapters.metatable").on_setup_client(self, config)
  local method = "taplo/didChangeSchemaAssociation"
  result.handlers = vim.tbl_extend("force", config.handlers or {}, {
    [method] = require("schema-companion.utils").add_hook_after(vim.tbl_get(config, "handlers", method), function(_, params, req)
      local client = vim.lsp.get_client_by_id(req.client_id)
      if not client or not params then
        return
      end

      for buf in pairs(client.attached_buffers) do
        if vim.uri.from_buf(buf) == params.documentUri then
          local ctx = require("schema-companion.context").read(buf, req.client_id)
          if ctx then
            ctx.adapter:observe(buf, ctx)
          end
          return
        end
      end
    end),
  })

  return result
end

M.observe = lsp.observe
M.setup = require("schema-companion.adapters.metatable").new(M)

return M
