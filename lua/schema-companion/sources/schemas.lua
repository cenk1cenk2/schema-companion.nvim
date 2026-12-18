---@class schema_companion.Source
local M = {}

M.name = "Schemas"

M.config = {}

---@param schemas schema_companion.Schema[]
---@return schema_companion.Schema[]
local function enrich_schemas(schemas)
  for _, schema in ipairs(schemas) do
    if schema.source then
      schema.source = ("%s/%s"):format(M.name, schema.source)
    else
      schema.source = M.name
    end
  end

  return schemas
end

---
---@param schemas schema_companion.Schema[]
---@return schema_companion.Source
function M.setup(schemas)
  local config = enrich_schemas(vim.deepcopy(schemas))
  for _, schema in ipairs(config) do
    if schema.uri and vim.fn.isabsolutepath(schema.uri) == 1 and not schema.uri:match("^%a[%w+.-]*://") then
      schema.uri = vim.uri.from_fname(schema.uri)
    end
  end

  return vim.tbl_extend("force", M, { config = config })
end

function M:get_schemas()
  return self.config
end

return M
