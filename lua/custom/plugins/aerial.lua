vim.pack.add { 'https://github.com/stevearc/aerial.nvim' }

require('aerial').setup {
  backends = { 'lsp' },
  filter_kind = false,
  show_guides = true,
  lsp = {
    priority = { marksman = 100 },
  },
}

vim.keymap.set('n', '<leader>g', '<cmd>AerialToggle<CR>', { desc = 'Toggle outline' })
