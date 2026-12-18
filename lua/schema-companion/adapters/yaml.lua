local M = {}
local adapter = require("schema-companion.adapters.metatable")

function M.on_setup_client(self, config)
  local result = adapter.on_setup_client(self, config)
  result.capabilities = vim.tbl_deep_extend("force", vim.lsp.protocol.make_client_capabilities(), config.capabilities or {}, {
    workspace = { didChangeConfiguration = { dynamicRegistration = true } },
  })

  return result
end

local function sequence(schemas)
  local documents = {}
  for _, schema in ipairs(schemas) do
    if not schema._document or documents[schema._document] then
      return nil
    end
    documents[schema._document] = { ["$ref"] = schema.uri }
  end

  for i = 1, schemas[1]._count do
    documents[i] = documents[i] or vim.empty_dict()
  end

  local content = vim.json.encode({ schemaSequence = documents })
  local path = vim.fs.joinpath(vim.fn.stdpath("cache"), "schema-companion", vim.fn.sha256(content) .. ".json")
  if not vim.uv.fs_stat(path) then
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    vim.fn.writefile({ content }, path)
  end

  return vim.uri.from_fname(path)
end

local function update(self)
  local client = self:get_client()
  client.settings = vim.deepcopy(client.settings)
  local settings = client.settings
  for _, key in ipairs(self.settings_path) do
    settings[key] = settings[key] or {}
    settings = settings[key]
  end

  local schemas = settings.schemas or vim.empty_dict()
  for uri, previous in pairs(self.applied or {}) do
    if vim.deep_equal(schemas[uri], previous.value) then
      schemas[uri] = previous.base
    end
  end

  self.applied = {}
  for _, override in pairs(self.overrides) do
    for _, uri in ipairs(override.uris) do
      local current = schemas[uri]
      local patterns = type(current) == "table" and vim.list_slice(current) or { current or nil }
      if not vim.list_contains(patterns, override.file) then
        table.insert(patterns, override.file)
        self.applied[uri] = self.applied[uri] or { base = current }
        schemas[uri] = #patterns == 1 and patterns[1] or patterns
        self.applied[uri].value = schemas[uri]
      end
    end
  end
  settings.schemas = schemas

  if not self.pending then
    self.pending = true
    vim.schedule(function()
      self.pending = false
      if vim.lsp.get_client_by_id(client.id) == client then
        client:notify("workspace/didChangeConfiguration", { settings = client.settings })
      end
    end)
  end
end

function M.on_update_schemas(self, bufnr, schemas)
  local wrapper = schemas[1]._count and schemas[1]._count > 1 and sequence(schemas) or nil
  local uris = wrapper and { wrapper } or vim.tbl_map(function(schema)
    return schema.uri
  end, schemas)
  local override = { file = vim.uri.from_buf(bufnr), uris = uris, wrapper = wrapper, schemas = schemas }
  if not vim.deep_equal(self.overrides[bufnr], override) then
    self.overrides[bufnr] = override
    update(self)
  end
end

function M.release(self, bufnr)
  if self.overrides[bufnr] then
    self.overrides[bufnr] = nil
    update(self)
  end
end

return M
