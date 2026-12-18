local M = { name = "jsonls" }
local lsp = require("schema-companion.lsp")

---@param bufnr number
---@param schemas schema_companion.Schema[]
---@return boolean
function M:on_update_schemas(bufnr, schemas)
  local entries = {}
  -- The JSON service compares globs to decoded URIs, keeping query and fragment delimiters encoded.
  local uri = vim.uri.decode(vim.uri.from_buf(bufnr)):gsub("#", "%%23"):gsub("%?", "%%3F")
  local pattern = uri:gsub("([%[%]{}*\\])", function(char)
    return ("\\x%02x"):format(char:byte())
  end)
  for _, schema in ipairs(schemas) do
    table.insert(entries, { fileMatch = { pattern }, uri = schema.uri })
  end

  self.overrides[bufnr] = #entries > 0 and entries or nil
  -- The server replaces its entire association list on every notification.
  return self:get_client():notify("json/schemaAssociations", { vim.iter(vim.tbl_values(self.overrides)):flatten():totable() })
end

---@param bufnr number
function M:release(bufnr)
  if self.overrides[bufnr] then
    self:on_update_schemas(bufnr, {})
  end
end

---@return schema_companion.Schema[]
function M:get_schemas_from_lsp()
  local schemas = {}
  for _, schema in ipairs(vim.tbl_get(self:get_client().settings, "json", "schemas") or {}) do
    if schema.url then
      table.insert(schemas, { uri = schema.url, name = schema.name, description = schema.description })
    end
  end

  return schemas
end

---@param bufnr number
---@param callback? fun(schemas: schema_companion.Schema[])
---@return schema_companion.Schema[]?
function M:match_schema_from_lsp(bufnr, callback)
  local configured = {}
  for _, schema in ipairs(self:get_schemas_from_lsp()) do
    configured[schema.uri] = schema
  end

  return lsp.status(self:get_client(), "json/languageStatus", { vim.uri.from_buf(bufnr) }, bufnr, function(response)
    return vim.tbl_map(function(uri)
      return configured[uri] or { uri = uri }
    end, response.schemas or {})
  end, callback)
end

M.observe = lsp.observe
M.setup = require("schema-companion.adapters.metatable").new(M)

return M
