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
    log.warn("failed lsp request: method=%s client=%s error=%s", method, client.name, err or response.err)
    return nil
  end

  return response and type(response.result) == "table" and response.result or nil
end

function M.status(client, method, params, bufnr, parse, callback)
  if not callback then
    local result = M.request_sync(client, method, params, bufnr)
    return result and parse(result)
  end

  client:request(method, params, function(err, result)
    if err then
      log.warn("failed lsp request: method=%s client=%s error=%s", method, client.name, err)
    elseif type(result) == "table" then
      callback(parse(result))
    end
  end, bufnr)
end

function M.observe(adapter, bufnr, ctx)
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
  end, 500)
end

function M.on_store_initialized(client_id, adapter)
  local client = vim.lsp.get_client_by_id(client_id)
  if not client then
    return
  end

  if adapter then
    require("schema-companion.adapters").write(client_id, adapter)
  end

  for bufnr in pairs(client.attached_buffers) do
    require("schema-companion.context").discover(bufnr, client)
  end
end

function M.has_store_initialized(client_id)
  return require("schema-companion.adapters").has_initialized(client_id)
end

return M
