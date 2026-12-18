local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
vim.opt.rtp:append(vim.fs.joinpath(root, "deps", "mini.test"))

require("mini.test").setup()
require("schema-companion").setup({})
