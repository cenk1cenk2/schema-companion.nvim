local M = { name = "tombi", persistent = true }
local lsp = require("schema-companion.lsp")

local function parse_schema(schema)
  return { name = schema.title, uri = schema.uri, description = schema.description, source = schema.catalogUri }
end

function M:on_update_schemas(bufnr, schemas)
  local path = vim.api.nvim_buf_get_name(bufnr)
  local uri = schemas[1].uri
  if self.overrides[path] == uri then
    return
  end

  if not self:get_client():notify("tombi/associateSchema", { uri = uri, fileMatch = { path }, force = true }) then
    return false
  end
  self.overrides[path] = uri
end

function M:get_schemas_from_lsp(bufnr)
  local response = lsp.request_sync(self:get_client(), "tombi/listSchemas", {}, bufnr)

  return vim.tbl_map(parse_schema, response and response.schemas or {})
end

function M:match_schema_from_lsp(bufnr, callback)
  return lsp.status(self:get_client(), "tombi/getStatus", { uri = vim.uri.from_buf(bufnr) }, bufnr, function(response)
    return type(response.schema) == "table" and { parse_schema(response.schema) } or {}
  end, callback)
end

M.observe = lsp.observe
M.setup = require("schema-companion.adapters.metatable").new(M)

return M
