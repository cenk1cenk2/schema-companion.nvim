local M = {}
local log = require("schema-companion.log")
local sync_timeout = 5000

---@param client vim.lsp.Client
---@param method string
---@param params? table
---@param bufnr? number
function M.request_sync(client, method, params, bufnr)
  local response, err = client:request_sync(method, params or {}, sync_timeout, bufnr)
  if err or (response and response.err) then
    log.debug("failed lsp request: method=%s client=%s error=%s", method, client.name, err or response.err)
    return nil
  end

  return response and type(response.result) == "table" and response.result or nil
end

---@param client vim.lsp.Client
---@param method string
---@param params table
---@param bufnr number
---@param parse fun(result: table): schema_companion.Schema[]
---@param callback? fun(schemas: schema_companion.Schema[])
---@return schema_companion.Schema[]?
function M.status(client, method, params, bufnr, parse, callback)
  if not callback then
    local result = M.request_sync(client, method, params, bufnr)
    return result and parse(result)
  end

  client:request(method, params, function(err, result)
    if err then
      log.debug("failed lsp request: method=%s client=%s error=%s", method, client.name, err)
    elseif type(result) == "table" then
      callback(parse(result))
    end
  end, bufnr)
end

---@param adapter schema_companion.Adapter
---@param bufnr number
---@param ctx schema_companion.Context
---@param store_ready? boolean
function M.observe(adapter, bufnr, ctx, store_ready)
  local refresh = store_ready and not (adapter.overrides and adapter.overrides[bufnr])
  if refresh and not vim.list_contains(adapter:get_sources(), require("schema-companion.sources.lsp")) then
    return
  end

  local context = require("schema-companion.context")
  local client = adapter:get_client()
  local ticket = {}
  ctx.pending = ticket
  vim.defer_fn(function()
    if context.read(bufnr, client.id) ~= ctx or ctx.pending ~= ticket then
      return
    end

    adapter:match_schema_from_lsp(bufnr, function(observed)
      if context.read(bufnr, client.id) ~= ctx or ctx.pending ~= ticket then
        return
      end
      if refresh then
        ctx.schemas = observed
        ctx.observed = nil
        return
      end
      local selected = {}
      for _, item in ipairs(ctx.schemas) do
        if item.uri then
          selected[item.uri] = item
        end
      end
      ctx.observed = vim.tbl_map(function(item)
        return selected[item.uri] or item
      end, observed)
    end)
  end, store_ready and 0 or 500)
end

---@param client_id number
---@param adapter? schema_companion.Adapter
function M.on_store_initialized(client_id, adapter)
  local client = vim.lsp.get_client_by_id(client_id)
  if not client then
    return
  end

  if adapter then
    require("schema-companion.adapters").write(client_id, adapter)
  end

  local context = require("schema-companion.context")
  for bufnr in pairs(client.attached_buffers) do
    local ctx = context.read(bufnr, client_id)
    if ctx and ctx.adapter.observe then
      if ctx.discovering then
        ctx.store_ready = true
      elseif ctx._discovered then
        M.observe(ctx.adapter, bufnr, ctx, true)
      end
    end
    context.discover(bufnr, client)
  end
end

---@param client_id number
---@return boolean
function M.has_store_initialized(client_id)
  return require("schema-companion.adapters").has_initialized(client_id)
end

return M
