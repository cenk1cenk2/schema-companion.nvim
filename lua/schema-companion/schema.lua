local M = {}

local lsp_source = require("schema-companion.sources.lsp")

--- Check if the given schema is valid.
---@param schema schema_companion.Schema
---@return boolean
function M.is_valid_schema(schema)
  if schema and schema.uri then
    return true
  end

  return false
end

--- Get the default schema for a placeholder value.
---@return schema_companion.Schema
function M.get_default_schema()
  return {
    name = "none",
    description = "No schema that matches",
    uri = nil,
  }
end

function M.get_default_schemas()
  return { M.get_default_schema() }
end

---@param schemas schema_companion.EnrichedSchema[]
function M.set_schemas(schemas)
  for _, schema in ipairs(schemas) do
    assert(schema.bufnr, "Schema is missing 'bufnr' field")
    assert(schema.client_id, "Schema is missing 'client_id' field")

    local selection = vim.deepcopy(schema)
    selection._document, selection._count = nil, nil
    require("schema-companion.context").set_schemas(schema.bufnr, schema.client_id, { selection })
  end
end

---@param bufnr number
---@param client_id number
---@param ctx schema_companion.Context
---@return schema_companion.Schema[]
function M.match_client(bufnr, client_id, ctx)
  local context = require("schema-companion.context")
  local matches, observed = {}, {}
  for _, source in ipairs(ctx.adapter:get_sources()) do
    if source.match then
      local items = source:match(ctx, bufnr)
      if source == lsp_source then
        observed = items
      else
        vim.list_extend(matches, items or {})
      end
    end
  end

  if context.read(bufnr, client_id) ~= ctx then
    return {}
  end

  if #matches > 0 then
    return context.set_schemas(bufnr, client_id, matches)
  end

  if not observed then
    return ctx.schemas
  end
  if ctx.adapter.release and ctx.adapter.overrides and ctx.adapter.overrides[bufnr] then
    return context.set_schemas(bufnr, client_id, {})
  end
  if ctx.adapter.persistent and ctx.schemas[1] and ctx.schemas[1].uri and not vim.list_contains(ctx.adapter:get_sources(), lsp_source) then
    return ctx.schemas
  end
  ctx.pending = nil
  ctx.schemas = observed
  ctx.observed = nil
  ctx._discovered = true

  return observed
end

--- Matches a schema to the given buffer.
---@param bufnr number?
---@return schema_companion.Schema[] | nil
function M.match(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local context = require("schema-companion.context")

  local ctxs = context.read_buffer_context(bufnr)

  local all = {}
  for client_id, ctx in pairs(ctxs) do
    vim.list_extend(all, M.enrich_schemas(M.match_client(bufnr, client_id, ctx)))
  end

  return all
end

---@param bufnr number
---@return schema_companion.EnrichedSchema[] | nil
function M.get_schemas(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  local buffer_context = require("schema-companion.context").read_buffer_context(bufnr)

  local schemas = {}
  for client_id, ctx in pairs(buffer_context) do
    local sources = ctx.adapter:get_sources()

    for _, source in pairs(sources) do
      if type(source.get_schemas) == "function" then
        schemas = vim.list_extend(schemas, M.enrich_schemas(source:get_schemas(ctx, bufnr) or {}, bufnr, client_id))
      end
    end
  end

  return schemas
end

---@param bufnr? number
---@return schema_companion.EnrichedSchema[] | nil
function M.get_matching_schemas(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  local buffer_context = require("schema-companion.context").read_buffer_context(bufnr)

  local schemas = {}
  for client_id, ctx in pairs(buffer_context) do
    schemas = vim.list_extend(schemas, M.enrich_schemas(ctx.schemas or {}, bufnr, client_id))
  end

  return schemas
end

---
---@param schemas schema_companion.Schema[]
---@param bufnr? number
---@param client_id? number
---@return schema_companion.EnrichedSchema[]
function M.enrich_schemas(schemas, bufnr, client_id)
  return vim.tbl_map(function(schema)
    local item = vim.tbl_extend("force", schema, { client_id = client_id, bufnr = bufnr })
    item._document, item._count = nil, nil

    return item
  end, schemas)
end

---@param bufnr? number
---@return string | nil
function M.get_current_schemas(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  local schemas = {}
  for _, ctx in pairs(require("schema-companion.context").read_buffer_context(bufnr)) do
    vim.list_extend(schemas, ctx.observed or ctx.schemas)
  end

  if #schemas == 0 then
    return nil
  end

  local first = schemas[1]

  return ("%s%s%s"):format(
    first.name or first.description or first.uri,
    first.source and (" (%s)"):format(first.source) or "",
    #schemas > 1 and (" (and +%d)"):format(#schemas - 1) or ""
  )
end

return M
