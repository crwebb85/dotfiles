local qf_properties = require('myconfig.quickfix').properties
local qf_preview = require('myconfig.quickfix').preview

local qf_bufnr = vim.api.nvim_get_current_buf()
local qf_win_id = vim.fn.win_getid()
local qf_is_loc = vim.fn.getwininfo(qf_win_id)[1].loclist == 1

vim.wo.spell = false

vim.keymap.set('n', '<CR>', function()
    if qf_properties.is_qf_preview_mode() then vim.cmd('pclose') end

    local row, _ = unpack(vim.api.nvim_win_get_cursor(0))
    local item_id = row
    if qf_is_loc then
        vim.cmd([[:ll ]] .. item_id)
    else
        vim.cmd([[:cc ]] .. item_id)
    end
    vim.cmd([[:norm zR ]]) --Open folds
end, {
    buffer = qf_bufnr,
    silent = true,
    desc = 'Custom - Quick Fix List: Go to quickfix item under cursor',
})
--https://github.com/romainl/vim-qf
--https://github.com/ten3roberts/qf.nvim
vim.keymap.set('n', '<C-p>', function(_)
    if qf_properties.is_qf_preview_mode() then
        qf_properties.set_qf_preview_mode(false)
        vim.cmd('pclose')
    else
        qf_preview.preview_quickfix_list()
        qf_properties.set_qf_preview_mode(true)
    end
end, {
    buffer = qf_bufnr,
    desc = 'Custom - Quick Fix List: Toggle preview mode',
})
local function remove_qf_items(filewin, start_line, end_line)
    local qf_list = require('myconfig.quickfix.api').get_list({
        filewin = filewin,
    })
    if qf_list == nil then return end
    local items = qf_list.items

    if #items == 0 then return end

    -- Remove items in reverse order to preserve indices
    for i = end_line, start_line, -1 do
        table.remove(items, i)
    end

    -- Replace items ('r') while keeping the existing quickfix title
    require('myconfig.quickfix.api').set_list(filewin, 'r', { items = items })

    -- Restore cursor position safely
    local new_line = math.min(start_line, #items)
    if new_line > 0 then vim.api.nvim_win_set_cursor(0, { new_line, 0 }) end
end

-- Delete current entry in Normal mode
vim.keymap.set('n', 'dd', function()
    local line = vim.fn.line('.')
    local filewin = require('myconfig.quickfix.api').get_filewinid(0)
    remove_qf_items(filewin, line, line)
end, { buffer = qf_bufnr, silent = true, desc = 'Delete quickfix entry' })

-- Delete selected entries in Visual mode
vim.keymap.set('x', 'd', function()
    local start_line = vim.fn.line('v')
    local end_line = vim.fn.line('.')
    if start_line > end_line then
        start_line, end_line = end_line, start_line
    end
    -- Exit visual mode before modifying the list
    vim.api.nvim_feedkeys(
        vim.api.nvim_replace_termcodes('<Esc>', true, false, true),
        'nx',
        false
    )
    local filewin = require('myconfig.quickfix.api').get_filewinid(0)
    remove_qf_items(filewin, start_line, end_line)
end, {
    buffer = qf_bufnr,
    silent = true,
    desc = 'Delete selected quickfix entries',
})

vim.api.nvim_create_autocmd('BufLeave', {
    callback = function(_)
        if qf_properties.is_qf_preview_mode() then vim.cmd('pclose') end
    end,
    buffer = qf_bufnr,
})

vim.api.nvim_create_autocmd('CursorHold', {
    callback = function(_)
        if qf_properties.is_qf_preview_mode() then
            qf_preview.preview_quickfix_list()
        end
    end,
    buffer = qf_bufnr,
})
