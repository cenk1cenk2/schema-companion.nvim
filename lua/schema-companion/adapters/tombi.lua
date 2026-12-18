local M = { name = "tombi", persistent = true }
local lsp = require("schema-companion.lsp")

local function parse_schema(schema)
  return { name = schema.title, uri = schema.uri, description = schema.description, source = schema.catalogUri }
end

---@param bufnr number
---@param schemas schema_companion.Schema[]
---@return boolean?
function M:on_update_schemas(bufnr, schemas)
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" then
    require("schema-companion.log").warn("Tombi needs a named file for a schema association")
    return false
  end
  local uri = schemas[1].uri
  if self.overrides[path] == uri then
    return
  end

  local pattern = path:gsub("([%[%]*?])", "[%1]")
  if not self:get_client():notify("tombi/associateSchema", { uri = uri, fileMatch = { pattern }, force = true }) then
    return false
  end
  self.overrides[path] = uri
end

---@param bufnr number
---@return schema_companion.Schema[]
function M:get_schemas_from_lsp(bufnr)
  local response = lsp.request_sync(self:get_client(), "tombi/listSchemas", {}, bufnr)

  return vim.tbl_map(parse_schema, response and response.schemas or {})
end

---@param bufnr number
---@param callback? fun(schemas: schema_companion.Schema[])
---@return schema_companion.Schema[]?
function M:match_schema_from_lsp(bufnr, callback)
  local selected = self.overrides[vim.api.nvim_buf_get_name(bufnr)]

  return lsp.status(self:get_client(), "tombi/getStatus", { uri = vim.uri.from_buf(bufnr) }, bufnr, function(response)
    if type(response.schema) == "table" then
      return { parse_schema(response.schema) }
    end

    -- Tombi 0.7.19 applies associations but omits them from getStatus.
    return selected and { { uri = selected } } or {}
  end, callback)
end

M.observe = lsp.observe
M.setup = require("schema-companion.adapters.metatable").new(M)

return M
