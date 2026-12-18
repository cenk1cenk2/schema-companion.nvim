---@class schema_companion.Matcher
local M = {}

M.name = "Cloud-Init"

M.config = {}

---
---@param config table
---@return schema_companion.Matcher
function M.setup(config)
  return vim.tbl_extend("force", M, { config = config or {} })
end

function M:match(_, bufnr)
  if vim.api.nvim_buf_get_lines(bufnr, 0, 1, false)[1]:match("^#cloud%-config%s*$") then
    return {
      {
        name = "cloud-init",
        uri = "https://raw.githubusercontent.com/canonical/cloud-init/main/cloudinit/config/schemas/versions.schema.cloud-config.json",
        source = M.name,
      },
    }
  end

  return {}
end

return M
