-- No plugins and nothing to download: Neovim starts offline. Colours are the terminal's own
-- 16-colour palette, so they follow its theme.

vim.g.mapleader = " "

vim.opt.termguicolors = false
vim.cmd.colorscheme("vim")

-- Editor options
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.expandtab = true
vim.opt.shiftwidth = 2
vim.opt.tabstop = 2
vim.opt.wrap = false
vim.opt.signcolumn = "yes"
vim.opt.undofile = true
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.splitright = true
vim.opt.splitbelow = true
