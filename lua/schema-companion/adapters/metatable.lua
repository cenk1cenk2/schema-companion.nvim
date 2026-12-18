---@diagnostic disable: missing-fields
local utils = require("schema-companion.utils")
local log = require("schema-companion.log")

---@type schema_companion.Adapter
---@diagnostic disable-next-line: missing-fields
local adapter = {
  on_setup_client = function(self, config)
    return vim.tbl_extend("force", config, {
      on_attach = utils.add_hook_after(config.on_attach, function(client, bufnr)
        local adapters = require("schema-companion.adapters")
        local bound = adapters.ctx[client.id]
        if not bound then
          bound = vim.tbl_extend("force", self, { overrides = {} })
          adapters.write(client.id, bound:set_client(client))
        end

        require("schema-companion.context").setup(bufnr, bound)
      end),
      on_exit = utils.add_hook_after(config.on_exit, function(_, _, client_id)
        require("schema-companion.adapters").delete(client_id)
      end),
    })
  end,
  set_client = function(self, client)
    self.client = client
    log.debug("adapter client set: adapter_name=%s client_id=%d", self.name, self.client.id)

    return self
  end,
  get_client = function(self)
    if not self.client then
      error(("adapter client not set: adapter_name=%s"):format(self.name))
    end

    return self.client
  end,
  get_sources = function(self)
    return self.ctx.sources
  end,
  get_schemas_from_lsp = function(self)
    log.debug("adapter get schemas from lsp, not implemented by default: adapter_name=%s", self.name)

    return {}
  end,
  match_schema_from_lsp = function(self)
    log.debug("adapter match schema from lsp, not implemented by default: adapter_name=%s", self.name)

    return {}
  end,
}

return {
  new = function(self)
    return function(config)
      local sources = utils.evaluate_property(config and config.sources) or {
        require("schema-companion.sources").lsp.setup(),
      }

      return vim.tbl_extend("keep", { ctx = { sources = sources } }, self, adapter)
    end
  end,
  on_setup_client = adapter.on_setup_client,
}
