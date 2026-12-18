local companion = require("schema-companion")
local MiniTest = require("mini.test")
local eq = MiniTest.expect.equality
local buffers, clients
local get_client = vim.lsp.get_client_by_id
local utils = require("schema-companion.utils")
local ensure = utils.ensure_and_return

local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      buffers, clients = {}, {}
      vim.lsp.get_client_by_id = function(id)
        return clients[id]
      end
    end,
    post_case = function()
      utils.ensure_and_return = ensure
      for _, buf in ipairs(buffers) do
        vim.api.nvim_buf_delete(buf, { force = true })
      end
      for id in pairs(clients) do
        companion.adapters.delete(id)
      end
      vim.lsp.get_client_by_id = get_client
    end,
  },
})

local function attach(config, id, path, settings)
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_set_name(buf, path)
  table.insert(buffers, buf)
  local client = clients[id]
    or {
      id = id,
      name = "test",
      settings = settings or {},
      attached_buffers = {},
      notify = function(self, method, params)
        self[method] = params
        return true
      end,
    }
  clients[id] = client
  client.attached_buffers[buf] = true
  config.on_attach(client, buf)

  return buf, client
end

local function pick(buf, id, uri)
  companion.set_schemas({ { bufnr = buf, client_id = id, uri = uri, name = uri or "none" } })
end

local a, b = "file:///a.json", "file:///b.json"

T["static schemas preserve server keywords and workspace-relative paths"] = function()
  local source = companion.sources.schemas.setup({ { uri = "kubernetes" }, { uri = "./schemas/app.json" }, { uri = "/a.json" } })
  local buf = attach(companion.setup_client(companion.adapters.yamlls.setup({ sources = { source } })), 11, "app.yaml")
  eq(
    vim.tbl_map(function(item)
      return item.uri
    end, companion.get_schemas(buf)),
    { "kubernetes", "./schemas/app.json", a }
  )
end

T["a late YAML store refreshes an empty match without forcing a schema"] = function()
  local config = companion.setup_client(companion.adapters.yamlls.setup())
  local buf, client = attach(config, 12, "late.yaml")
  client.request_sync = function()
    return { result = {} }
  end
  eq(companion.match(buf), {})
  client.request = function(_, _, _, callback)
    callback(nil, { { uri = a } })
  end
  config.handlers["yaml/schema/store/initialized"](nil, {}, { client_id = 12 })
  eq(
    vim.wait(1000, function()
      return companion.get_current_schemas(buf) ~= nil
    end),
    true
  )
  eq(companion.get_matching_schemas(buf)[1].uri, a)
  eq(client.settings, {})
end

T["a pending picker retains its original buffer and client across attaches"] = function()
  local source = companion.sources.schemas.setup({ { uri = a } })
  local config = companion.setup_client(companion.adapters.jsonls.setup({ sources = { source } }))
  local first, client = attach(config, 1, "one/data.json")
  local choices = companion.get_schemas(first)
  local second = attach(config, 2, "two/data.json")
  companion.get_schemas(second)
  companion.set_schemas(choices)
  eq(client["json/schemaAssociations"][1][1].fileMatch, { vim.uri.from_buf(first) })
  eq(clients[2]["json/schemaAssociations"], nil)
end

T["clearing one JSON file leaves the other association active"] = function()
  local config = companion.setup_client(companion.adapters.jsonls.setup({ sources = {} }))
  local first, client = attach(config, 3, "a.json")
  local second = attach(config, 3, "b.json")
  pick(first, 3, a)
  pick(second, 3, b)
  pick(first, 3, nil)
  eq(client["json/schemaAssociations"][1], { { fileMatch = { vim.uri.from_buf(second) }, uri = b } })
end

T["YAML preserves configured globs and sibling files when switching and resetting"] = function()
  local config = companion.setup_client(companion.adapters.yamlls.setup({ sources = {} }))
  local first, client = attach(config, 4, "one.yaml", { yaml = { schemas = { [a] = "*.user.yaml" } } })
  local second = attach(config, 4, "two.yaml")
  pick(first, 4, a)
  pick(second, 4, a)
  pick(second, 4, b)
  eq(client.settings.yaml.schemas[a], { "*.user.yaml", vim.uri.from_buf(first) })
  pick(first, 4, nil)
  pick(second, 4, nil)
  eq(client.settings.yaml.schemas, { [a] = "*.user.yaml" })
end

T["Helm keeps the default template association and quotes literal filenames"] = function()
  local config = companion.setup_client(companion.adapters.helmls.setup())
  local buf, client = attach(config, 13, "templates/app(copy)*.yaml")
  pick(buf, 13, a)
  local schemas = client.settings["helm-ls"].yamlls.config.schemas
  eq(schemas.kubernetes, "templates/**")
  eq(schemas[a], vim.uri.from_fname(vim.fn.getcwd()) .. "/templates/app\\(copy\\)\\*.yaml")
end

T["TOML servers receive their own document identifiers"] = function()
  local buf, client = attach(companion.setup_client(companion.adapters.taplo.setup({ sources = {} })), 5, "one.toml")
  pick(buf, 5, a)
  local uri = vim.uri.from_buf(buf)
  eq(client["taplo/associateSchema"], { documentUri = uri, schemaUri = a, rule = { url = uri } })
  local other, tombi = attach(companion.setup_client(companion.adapters.tombi.setup({ sources = {} })), 6, "two files.toml")
  pick(other, 6, b)
  eq(tombi["tombi/associateSchema"].fileMatch, { vim.api.nvim_buf_get_name(other) })
end

T["an observed JSON schema is never forced back on the server"] = function()
  local buf, client = attach(companion.setup_client(companion.adapters.jsonls.setup()), 7, "data.jsonc")
  client.request_sync = function()
    return { result = { schemas = { a } } }
  end
  eq(companion.match(buf)[1].uri, a)
  eq(client["json/schemaAssociations"], nil)
  pick(buf, 7, b)
  companion.match(buf)
  eq(client["json/schemaAssociations"][1], {})
end

T["LemMinX restores configured rules after an exact override"] = function()
  local config = companion.setup_client(companion.adapters.lemminx.setup())
  local settings = { xml = { catalogs = { "catalog.xml" }, fileAssociations = { { pattern = "*.xml", systemId = "base.xsd" } } } }
  local buf, client = attach(config, 8, "one/data[1].xml", vim.deepcopy(settings))
  attach(config, 8, "two/data[1].xml")
  pick(buf, 8, "file:///local.xsd")
  local rules = client["workspace/didChangeConfiguration"].settings.xml.fileAssociations
  eq(client.settings.xml.fileAssociations, rules)
  eq(rules[1], { pattern = vim.fn.getcwd() .. "/one/data\\[1\\].xml", systemId = "file:///local.xsd" })
  eq(rules[2], settings.xml.fileAssociations[1])
  pick(buf, 8, nil)
  eq(client["workspace/didChangeConfiguration"].settings, settings)
end

T["document gaps and repeated kinds keep their positions until a manual pick"] = function()
  local matchers = companion.sources.matchers
  local sources = { matchers.kubernetes.setup(), matchers.backstage.setup() }
  local buf, client = attach(companion.setup_client(companion.adapters.yamlls.setup({ sources = sources })), 9, "resources.yaml")
  utils.ensure_and_return = function(uri)
    if uri:find("pod%-v1") then
      return { uri = a }
    elseif uri:find("component%.v1alpha1") then
      return { uri = b }
    end
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
    "# header",
    "---",
    "kind: Pod",
    "apiVersion: v1",
    "---",
    "kind: Pod",
    "---",
    "apiVersion: v1",
    "---",
    "---",
    "apiVersion: backstage.io/v1alpha1",
    "kind: Component",
    "---",
    "apiVersion: v1",
    "kind: Pod",
  })
  companion.match(buf)
  local wrapper = next(client.settings.yaml.schemas)
  local sequence = vim.json.decode(vim.fn.readfile(vim.uri.to_fname(wrapper))[1]).schemaSequence
  eq(sequence, { { ["$ref"] = a }, vim.empty_dict(), vim.empty_dict(), vim.empty_dict(), { ["$ref"] = b }, { ["$ref"] = a } })
  table.insert(sources, {
    match = function()
      return { { uri = "file:///common.json" } }
    end,
  })
  companion.match(buf)
  local combined = next(client.settings.yaml.schemas)
  local mixed = vim.json.decode(vim.fn.readfile(vim.uri.to_fname(combined))[1]).schemaSequence
  eq(mixed[2], { ["$ref"] = "file:///common.json" })
  eq(mixed[5].allOf, { { ["$ref"] = b }, { ["$ref"] = "file:///common.json" } })
  companion.set_schemas({ companion.get_matching_schemas(buf)[1] })
  eq(client.settings.yaml.schemas, { [a] = vim.uri.from_buf(buf) })
end

T["Helm values stay inside the nearest chart"] = function()
  local root = vim.fn.tempname()
  vim.fn.mkdir(root .. "/charts/sub", "p")
  vim.fn.writefile({}, root .. "/Chart.yaml")
  vim.fn.writefile({}, root .. "/values.schema.json")
  vim.fn.writefile({}, root .. "/charts/sub/Chart.yaml")
  local config = companion.setup_client(companion.adapters.yamlls.setup({ sources = { companion.sources.matchers.helm_values.setup() } }))
  local parent = attach(config, 10, root .. "/values.yaml")
  local child = attach(config, 10, root .. "/charts/sub/values.yaml")
  local unrelated = attach(config, 10, root .. "/other.yaml")
  eq(companion.match(parent)[1].uri, vim.uri.from_fname(root .. "/values.schema.json"))
  eq(companion.match(child), {})
  eq(companion.match(unrelated), {})
  vim.fn.delete(root, "rf")
end

return T
