local documents = require("schema-companion.sources.matchers.documents")
local utils = require("schema-companion.utils")
local M = { name = "Backstage", config = { version = "latest" } }

function M.setup(config)
  return vim.tbl_extend("force", M, { config = vim.tbl_extend("force", M.config, config or {}) })
end

function M:match(_, bufnr)
  return documents.match(bufnr, function(resource)
    if not resource.version or not resource.group:match("backstage%.io$") then
      return nil
    end

    return utils.ensure_and_return(
      ("https://raw.githubusercontent.com/nyyakko/backstage-json-schema/master/%s/%s.%s.schema.json"):format(self.config.version, resource.kind:lower(), resource.version:lower()),
      { name = ("%s@%s/%s [%s]"):format(resource.kind, resource.group, resource.version, self.config.version), source = self.name }
    )
  end)
end

return M
