local M = {}
local adapter = require("schema-companion.adapters.metatable")

---@param self schema_companion.Adapter
---@param config vim.lsp.ClientConfig
---@return vim.lsp.ClientConfig
function M.on_setup_client(self, config)
  local result = adapter.on_setup_client(self, config)
  result.capabilities = vim.tbl_deep_extend("force", vim.lsp.protocol.make_client_capabilities(), config.capabilities or {}, {
    workspace = { didChangeConfiguration = { dynamicRegistration = true } },
  })

  return result
end

---@param schemas schema_companion.Schema[]
---@return string?
local function sequence(schemas)
  local documents, common = {}, {}
  local count = 1
  for _, schema in ipairs(schemas) do
    local refs = common
    if schema._document then
      count = schema._count
      refs = documents[schema._document] or {}
      documents[schema._document] = refs
    end
    table.insert(refs, { ["$ref"] = schema.uri })
  end

  if count == 1 then
    return nil
  end

  for i = 1, count do
    local refs = vim.list_extend(documents[i] or {}, common)
    documents[i] = #refs > 1 and { allOf = refs } or refs[1] or vim.empty_dict()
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
    -- Supplying config replaces helm-ls's default template association.
    settings[key] = settings[key] or (key == "config" and { schemas = { kubernetes = "templates/**" } } or {})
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

---@param self schema_companion.Adapter
---@param bufnr number
---@param schemas schema_companion.Schema[]
function M.on_update_schemas(self, bufnr, schemas)
  local wrapper = sequence(schemas)
  local uris = wrapper and { wrapper } or vim.tbl_map(function(schema)
    return schema.uri
  end, schemas)
  local file = vim.uri.from_buf(bufnr):gsub("([()%*!+@])", "\\%1")
  local override = { file = file, uris = uris, wrapper = wrapper, schemas = schemas }
  if not vim.deep_equal(self.overrides[bufnr], override) then
    self.overrides[bufnr] = override
    update(self)
  end
end

---@param self schema_companion.Adapter
---@param bufnr number
function M.release(self, bufnr)
  if self.overrides[bufnr] then
    self.overrides[bufnr] = nil
    update(self)
  end
end

return M
