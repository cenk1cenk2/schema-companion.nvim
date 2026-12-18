local documents = require("schema-companion.sources.matchers.documents")
local utils = require("schema-companion.utils")
local M = { name = "Kubernetes", config = { version = "master" } }
local configs = setmetatable({}, { __mode = "k" })

function M.setup(config)
  local options = vim.tbl_extend("force", { version = "master" }, config or {})
  configs[options] = true
  M.config = options

  return vim.tbl_extend("force", M, { config = options })
end

function M.set_version(version)
  M.config.version = version
  for config in pairs(configs) do
    config.version = version
  end

  return version
end

function M.get_version()
  return M.config.version
end

function M.change_version()
  vim.ui.input({ prompt = "Kubernetes version", default = M.get_version() }, function(version)
    if version and version ~= "" then
      M.set_version(version)
    end
  end)
end

local builtin = { apps = true, batch = true, autoscaling = true, policy = true }

function M:match(_, bufnr)
  return documents.match(bufnr, function(resource)
    local group, version, kind = resource.group, resource.version, resource.kind
    if group:match("backstage%.io$") then
      return nil
    end

    local api = version and group .. "/" .. version or group
    if not version or builtin[group] or (group:match("%.k8s%.io$") and group ~= "gateway.networking.k8s.io") then
      local suffix = version and group:match("^[^.]+") .. "-" .. version or group

      return utils.ensure_and_return(
        ("https://raw.githubusercontent.com/yannh/kubernetes-json-schema/master/%s-standalone-strict/%s-%s.json"):format(self.config.version, kind:lower(), suffix:lower()),
        { name = ("%s@%s [%s]"):format(kind, api, self.config.version), source = self.name }
      )
    end

    return utils.ensure_and_return(
      ("https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/%s/%s_%s.json"):format(group:lower(), kind:lower(), version:lower()),
      { name = ("%s@%s"):format(kind, api), source = self.name .. "/CRD" }
    )
  end)
end

return M
