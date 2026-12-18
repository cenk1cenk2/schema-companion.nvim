local M = { ctx = {} }
local log = require("schema-companion.log")
local schema = require("schema-companion.schema")

---@param bufnr? number
---@return table<number, schema_companion.Context>
function M.read_buffer_context(bufnr)
  return M.ctx[bufnr or vim.api.nvim_get_current_buf()] or {}
end

---@param bufnr number?
---@param client_id number
---@return schema_companion.Context?
function M.read(bufnr, client_id)
  return M.read_buffer_context(bufnr)[client_id]
end

---@param bufnr number?
---@param client_id number
---@param context table
---@return schema_companion.Context
function M.write(bufnr, client_id, context)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  M.ctx[bufnr] = M.ctx[bufnr] or {}
  M.ctx[bufnr][client_id] = vim.tbl_extend("force", M.ctx[bufnr][client_id] or {}, context)

  return M.ctx[bufnr][client_id]
end

---@param bufnr number
---@param client_id number
function M.delete(bufnr, client_id)
  local ctx = M.read(bufnr, client_id)
  if not ctx then
    return
  end

  M.ctx[bufnr][client_id] = nil
  if not next(M.ctx[bufnr]) then
    M.ctx[bufnr] = nil
  end
  if ctx.adapter.release then
    ctx.adapter:release(bufnr)
  end
end

---@param bufnr number
function M.delete_buffer_context(bufnr)
  for client_id in pairs(M.read_buffer_context(bufnr)) do
    M.delete(bufnr, client_id)
  end
end

---@param bufnr number
---@param client_id number
---@return schema_companion.Schema[]?
function M.get_schemas(bufnr, client_id)
  local ctx = M.read(bufnr, client_id)
  return ctx and ctx.schemas
end

---@param bufnr number
---@param client_id number
---@return boolean
function M.had_discovered(bufnr, client_id)
  local ctx = M.read(bufnr, client_id)
  return ctx and ctx._discovered or false
end

---@param bufnr number
---@param client vim.lsp.Client
function M.discover(bufnr, client)
  local ctx = M.read(bufnr, client.id)
  if not ctx or ctx._discovered or ctx.discovering then
    return
  end

  ctx.discovering = true
  log.debug("discovering schemas: bufnr=%d client_id=%d", bufnr, client.id)
  local ok, err = xpcall(schema.match_client, debug.traceback, bufnr, client.id, ctx)
  ctx.discovering = false
  if not ok then
    log.error("schema discovery failed: %s", err)
  elseif ctx.store_ready and M.read(bufnr, client.id) == ctx then
    ctx.store_ready = nil
    require("schema-companion.lsp").observe(ctx.adapter, bufnr, ctx, true)
  end
end

---@param bufnr number
---@param client_id number
---@param schemas schema_companion.Schema[]
---@return schema_companion.Schema[]?
function M.set_schemas(bufnr, client_id, schemas)
  local ctx = M.read(bufnr, client_id)
  if not ctx then
    return
  end

  local adapter = ctx.adapter
  if not schemas[1] or not schemas[1].uri then
    if adapter.release then
      adapter:release(bufnr)
    elseif adapter.persistent then
      log.warn("%s cannot remove a schema association. Select another schema or restart the client.", adapter.name)
      return ctx.schemas
    else
      adapter:on_update_schemas(bufnr, schemas)
    end
  elseif adapter:on_update_schemas(bufnr, schemas) == false then
    return ctx.schemas
  end

  log.debug("setting schemas: bufnr=%d client_id=%d #schemas=%d", bufnr, client_id, #schemas)
  ctx = M.write(bufnr, client_id, { schemas = schemas, _discovered = true })
  ctx.discovering, ctx.store_ready, ctx.observed, ctx.pending = nil, nil, nil, nil
  if adapter.observe then
    adapter:observe(bufnr, ctx)
  end

  return ctx.schemas
end

---@param bufnr number
---@param adapter schema_companion.Adapter
function M.setup(bufnr, adapter)
  local client = adapter:get_client()
  local ctx = M.write(bufnr, client.id, { adapter = adapter, schemas = schema.get_default_schemas(), _discovered = false })

  vim.schedule(function()
    if M.read(bufnr, client.id) == ctx then
      M.discover(bufnr, client)
    end
  end)
end

vim.api.nvim_create_autocmd({ "LspDetach", "BufDelete", "BufWipeout" }, {
  group = vim.api.nvim_create_augroup("schema-companion-context", {}),
  callback = function(e)
    if e.event == "LspDetach" then
      M.delete(e.buf, e.data.client_id)
    else
      M.delete_buffer_context(e.buf)
    end
  end,
})

return M
