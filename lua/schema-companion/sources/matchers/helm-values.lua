local M = { name = "Helm values" }

function M.setup()
  return M
end

function M:match(ctx, bufnr)
  local path = vim.api.nvim_buf_get_name(bufnr)
  if ctx.adapter.name ~= "yamlls" or vim.fs.basename(path) ~= "values.yaml" then
    return {}
  end

  local chart = vim.fs.root(bufnr, "Chart.yaml")
  if not chart then
    return {}
  end

  local schema = vim.fs.joinpath(chart, "values.schema.json")
  if vim.fn.filereadable(schema) ~= 1 then
    return {}
  end

  return { { name = vim.fs.basename(chart), uri = vim.uri.from_fname(schema), source = self.name } }
end

return M
