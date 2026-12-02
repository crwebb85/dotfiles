local get_icon = require('myconfig.icons').get_icon
local config = require('myconfig.config')

local M = {}

function M.setup_tokyonight()
    require('tokyonight.colors').setup()
    local color = 'tokyonight'
    vim.cmd.colorscheme(color)
end

function M.setup_mini_icons()
    require('mini.icons').setup({
        style = config.nerd_font_enabled and 'glyph' or 'ascii',
    })
end

function M.setup_oil()
    --From https://www.reddit.com/r/neovim/comments/1egmpag/comment/lg2epw8/?utm_source=share&utm_medium=web3x&utm_name=web3xcss&utm_term=1&utm_content=share_button

    local group_id =
        vim.api.nvim_create_augroup('oil_open_on_start', { clear = true })
    vim.api.nvim_create_autocmd('BufEnter', {
        group = group_id,
        desc = 'OIL replacement for Netrw',
        pattern = '*',
        once = true,
        callback = function()
            vim.schedule(function()
                local buffer_name = vim.api.nvim_buf_get_name(0)
                if vim.fn.isdirectory(buffer_name) == 0 then return end

                -- Ensure no buffers remain with the directory name
                vim.api.nvim_set_option_value('bufhidden', 'wipe', { buf = 0 })
                require('oil').open(vim.fn.expand('%:p:h'))
            end)
        end,
    })

    require('oil').setup({
        default_file_explorer = true,
        delete_to_trash = true,
        -- watch the filesystem for changes and reload oil
        watch_for_changes = true,
        view_options = {
            show_hidden = true,
            is_always_hidden = function(name, _)
                return name == '...' or name == '..'
            end,
        },
        keymaps = {
            ['<leader>gf'] = {
                callback = function()
                    local oil = require('oil')
                    local entry = oil.get_cursor_entry()

                    if entry == nil then return end
                    if entry['type'] == 'file' then
                        local dir = oil.get_current_dir()
                        local fileName = entry['name']
                        local fullName = dir .. fileName
                        require('myconfig.utils.image_preview').preview_image(
                            vim.fs.normalize(fullName)
                        )
                    end
                end,
                desc = 'Oil: Open image preview',
                mode = 'n',
            },
            ['yp'] = {
                -- from https://www.reddit.com/r/neovim/comments/1czp9zr/comment/l5hv900/?utm_source=share&utm_medium=web3x&utm_name=web3xcss&utm_term=1&utm_content=share_button
                desc = 'Oil: Copy filepath to system clipboard',
                callback = function()
                    require('oil.actions').copy_entry_path.callback()
                    vim.fn.setreg('+', vim.fn.getreg(vim.v.register))
                end,
                mode = 'n',
            },
            ['yP'] = {
                -- from https://www.reddit.com/r/neovim/comments/1czp9zr/comment/l5ke7fv/?utm_source=share&utm_medium=web3x&utm_name=web3xcss&utm_term=1&utm_content=share_button
                desc = 'Oil: Copy relative filepath to system clipboard',
                callback = function()
                    local entry = require('oil').get_cursor_entry()
                    local dir = require('oil').get_current_dir()
                    if not entry or not dir then return end

                    local relpath = vim.fn.fnamemodify(dir, ':.')
                    vim.fn.setreg('+', relpath .. entry.name)
                end,
                mode = 'n',
            },
            ['<C-q>'] = {
                desc = 'Oil: Append file to quick fix list',
                callback = function()
                    local dir = require('oil').get_current_dir()
                    if not dir then return end

                    local items = vim.fn.getqflist()

                    local start_line = vim.api.nvim_win_get_cursor(0)[1]
                    local end_line = start_line
                    if vim.tbl_contains({ 'v', 'V' }, vim.fn.mode()) then
                        local start_pos = vim.fn.getpos('v')
                        local end_pos = vim.fn.getpos('.')
                        start_line = start_pos[2]
                        end_line = end_pos[2]
                        if end_line < start_line then
                            start_line, end_line = end_line, start_line
                        end
                    end

                    for lnum = start_line, end_line do
                        local entry = require('oil').get_entry_on_line(0, lnum)
                        if entry and entry.type == 'file' then
                            local file_path = dir .. entry.name
                            table.insert(items, {
                                text = file_path,
                                filename = file_path,
                                row = 0,
                                col = 0,
                                valid = 1,
                            })
                        end
                    end

                    vim.fn.setqflist({}, ' ', {
                        title = 'Oil Appended Files',
                        items = items,
                    })
                end,
                mode = { 'n', 'x' },
            },
        },
    })

    ---@param actions oil.Action[]
    ---@return string[]
    local function get_created_file_paths(actions)
        ---@type string[]
        local paths = {}
        for _, action in ipairs(actions) do
            if
                action ~= nil
                and action.type == 'create'
                and action.entry_type == 'file'
            then
                local scheme, posix_path =
                    require('oil.util').parse_url(action.url)
                if scheme == 'oil://' and type(posix_path) == 'string' then
                    local path = require('oil.fs').posix_to_os_path(posix_path)

                    table.insert(paths, path)
                end
            end
        end
        return paths
    end

    ---Replaces the new file with a skeleton if it matches a known
    ---filename schema
    ---@param filepath string
    local function handle_new_file_skeletons(filepath)
        if not require('myconfig.utils.path').is_file_empty(filepath) then
            return
        end

        ---@type string?
        local template = nil

        --Determine the template to use
        local extension =
            require('myconfig.utils.path').get_file_extension(filepath)
        if extension == 'ipynb' then
            template = vim.fn.join(
                require('myconfig.notebook.jupytext').default_new_template(),
                '\n'
            )
        end

        --Write the template to the file
        if template ~= nil then
            -- replace file with skeleton
            local file, err = io.open(filepath, 'w')
            if not file then error(err) end
            file:write(template)
            file:close()
        end
    end

    vim.api.nvim_create_autocmd('User', {
        pattern = 'OilActionsPost',
        callback = function(event)
            local paths = get_created_file_paths(event.data.actions)
            for _, path in ipairs(paths) do
                local ok, err = pcall(handle_new_file_skeletons, path)
                if not ok and err ~= nil then
                    vim.schedule(function() error(err) end)
                end
            end
        end,
    })

    vim.keymap.set({ 'n' }, '<leader>ol', '<CMD>Oil<CR>', {
        desc = 'Oil: Open parent directory',
    })
end

function M.which_key()
    require('which-key').setup({

        -- https://github.com/folke/which-key.nvim/issues/648#issuecomment-2226881346
        -- delay >= vim.o.timeoutlen for conflicting keymaps to work
        -- By work I mean
        -- keymap <leader>f should activate if <leader>f is quickly pressed
        -- but keymap <leader>ff should activate if the keys are pressed a bit slower
        -- I may need to adjust these numbers so the delays feel right but that is how to make it work
        -- with that said descriptions aren't necessary correct and it still
        -- doesn't behave exactly like it used to

        -- delay = vim.o.timeoutlen,
        delay = 1500,
    })

    local wk = require('which-key')
    -- Note don't forget to update this if I change the mapping namespaces
    wk.add({
        {
            '[h',
            mode = { 'x', 'n' },
            group = 'Prev git hunk mappings',
        },
        {
            ']h',
            mode = { 'x', 'n' },
            group = 'Next git hunk mappings',
        },
        {
            '[H',
            mode = { 'x', 'n' },
            group = 'Prev git hunk extreme mappings',
        },
        {
            ']H',
            mode = { 'x', 'n' },
            group = 'Next git hunk extreme mappings',
        },
        {
            '[d',
            mode = { 'x', 'n' },
            group = 'Prev diagnostics mappings',
        },
        {
            ']d',
            mode = { 'x', 'n' },
            group = 'Next diagnostics mappings',
        },
        {
            '[D',
            mode = { 'x', 'n' },
            group = 'Prev diagnostics extreme mappings',
        },
        {
            ']D',
            mode = { 'x', 'n' },
            group = 'Next diagnostics extreme mappings',
        },

        {
            '[g',
            mode = { 'x', 'n' },
            group = 'Prev lsp/comment navigation mappings',
        },
        {
            ']g',
            mode = { 'x', 'n' },
            group = 'Next lsp/comment navigation mappings',
        },
        {
            '[G',
            mode = { 'x', 'n' },
            group = 'Prev extreme lsp/comment navigation mappings',
        },
        {
            ']G',
            mode = { 'x', 'n' },
            group = 'Next extreme lsp/comment navigation mappings',
        },
        {
            '[gc',
            mode = { 'x', 'n' },
            group = 'Prev comment mappings',
        },
        {
            ']gc',
            mode = { 'x', 'n' },
            group = 'Next comment mappings',
        },
        {
            '[Gc',
            mode = { 'x', 'n' },
            group = 'Prev extreme comment mappings',
        },
        {
            ']Gc',
            mode = { 'x', 'n' },
            group = 'Next extreme comment mappings',
        },
        {
            '[gr',
            mode = { 'x', 'n' },
            group = 'Prev lsp reference navigation mappings',
        },
        {
            ']gr',
            mode = { 'x', 'n' },
            group = 'Next lsp reference navigation mappings',
        },
        {
            '[Gr',
            mode = { 'x', 'n' },
            group = 'Prev extreme lsp reference navigation mappings',
        },
        {
            ']Gr',
            mode = { 'x', 'n' },
            group = 'Next extreme lsp reference navigation mappings',
        },
        {
            '[v',
            mode = { 'x', 'n' },
            group = 'Prev misc mappings (parameters, tests, function names, casts)',
        },
        {
            ']v',
            mode = { 'x', 'n' },
            group = 'Next misc mappings (parameters, tests, function names, casts)',
        },
        {
            '[vm',
            mode = { 'x', 'n' },
            group = 'Prev function name mappings',
        },
        {
            ']vm',
            mode = { 'x', 'n' },
            group = 'Next function name mappings',
        },

        {
            '[vt',
            mode = { 'x', 'n' },
            group = 'Prev  tests mappings',
        },
        {
            ']vt',
            mode = { 'x', 'n' },
            group = 'Next tests mappings',
        },
        {
            --TODO clean these up so that they work for all my navigation mappings
            ']w',
            mode = { 'x', 'n' },
            group = 'Multicursor navigation',
        },
        {
            --TODO clean these up so that they work for all my navigation mappings
            '[w',
            mode = { 'x', 'n' },
            group = 'Multicursor navigation',
        },
        {
            '<leader>e',
            mode = { 'n' },
            group = 'Harpoon mappings',
        },
        {
            '<leader>x',
            mode = { 'n', 'x' },
            group = 'Debugger mappings',
        },
        {
            '<leader>f',
            mode = { 'n', 'x' },
            group = 'mini.pick mappings',
        },
        {
            '<leader>fg',
            mode = { 'n', 'x' },
            group = 'mini.pick lsp mappings',
        },
        {
            '<leader>fgr',
            mode = { 'n', 'x' },
            group = 'mini.pick lsp reference mappings',
        },
        {
            '<leader>fn',
            mode = { 'n', 'x' },
            group = 'mini.pick notes mappings',
        },
        {
            '<leader>fz',
            mode = { 'n', 'x' },
            group = 'mini.pick misc mappings (notes, projects, pocs)',
        },
        {
            '<leader>g',
            mode = { 'n', 'x' },
            group = 'Git mappings',
        },
        {
            '<leader>gh',
            mode = { 'n' },
            group = 'Git history mappings',
        },
        {
            '<leader>gl',
            mode = { 'n', 'x' },
            group = 'Git repo link mappings',
        },
        {
            '<leader>gb',
            mode = { 'n' },
            group = 'Git signs/blame mappings',
        },
        {
            '<leader>s',
            mode = { 'n' },
            group = 'Substitute.nvim',
        },
        {
            '<leader>o',
            mode = { 'n', 'x' },
            group = 'Overseer/Oil mappings',
        },
        {
            '<leader>q',
            mode = { 'n', 'x' },
            group = 'Quickfix mappings',
        },
        {
            '<leader>t',
            mode = { 'n' },
            group = 'Neotest mappings',
        },
        {
            '<leader>v',
            mode = { 'n' },
            group = 'Misc mappings (swaps, add lines, treesj) ',
        },
        {
            '<leader>vn',
            mode = { 'n' },
            group = 'Swap next treesitter node mappings',
        },
        {
            '<leader>vp',
            mode = { 'n' },
            group = 'Swap previous treesitter node mappings',
        },
        {
            '<leader>vo',
            mode = { 'n' },
            group = 'Add lines above/below mappings',
        },
        {
            '<leader>vt',
            mode = { 'n' },
            group = 'Treesj mappings',
        },
        {
            '<leader>w',
            mode = { 'n', 'x' },
            group = 'Multicursor mappings',
        },
        {
            '<leader>i',
            mode = { 'n', 'x' },
            group = 'Molten mappings',
        },
        {
            'a=',
            mode = { 'x', 'o' },
            group = 'Select assignment parts mappings',
        },
        {
            'i=',
            mode = { 'x', 'o' },
            group = 'Select assignment parts mappings',
        },
        {
            'av',
            mode = { 'x', 'o' },
            group = 'Select around misc mappings',
        },
        {
            'iv',
            mode = { 'x', 'o' },
            group = 'Select around misc mappings',
        },
        {
            'ag',
            mode = { 'x', 'o' },
            group = 'Select around misc g mappings (comments, indent)',
        },
        {
            'ig',
            mode = { 'x', 'o' },
            group = 'Select around misc mappings (comments, indent)',
        },

        {
            'avg',
            mode = { 'x', 'o' },
            group = 'Select around misc g mappings (extra comments)',
        },
        {
            'ivg',
            mode = { 'x', 'o' },
            group = 'Select around misc mappings (extra comments)',
        },
        --Note: coerce namespaces added in setup_coerce()
    })
end

function M.better_escape()
    require('better_escape').setup({
        -- Note: I was using `default_mappings = false` but there seems to
        -- be a bug causing the mappings field to no longer work when I do that
        -- as a result I switched to setting it to `true` and disabling the keys
        -- I don't want in the mappings field
        default_mappings = true,
        mappings = {
            i = {
                j = {
                    -- These can all also be functions
                    k = '<Esc>',
                    j = false,
                },
            },
            c = {
                j = {
                    k = '<C-c>',
                    j = false,
                },
            },
            t = {
                j = {
                    k = '<C-\\><C-n>',
                },
            },
            -- -- NOTE:
            -- -- `jk` keymap sucks for escaping visual mode because going down with
            -- -- `j` and then overshooting so you use `k` is extremely common
            v = {
                j = {
                    k = false,
                },
            },
            s = {
                j = {
                    k = '<Esc>',
                },
            },
        },
    })
end

function M.setup_kulala()
    require('kulala').setup({
        global_keymaps = true,
        global_keymaps_prefix = '<leader>R',
        kulala_keymaps_prefix = '',
        contenttypes = {
            --- Adding this content type makes json error responses get formatted correctly
            --- Note: using `%+` instead of `+` because of issue https://github.com/mistweaverco/kulala.nvim/issues/837
            ['application/problem%+json'] = 'application/json',
        },
    })
end

function M.setup_diffview()
    local actions = require('diffview.actions')
    local diffview_keymaps = {
        {
            'n',
            '<leader>ggT',
            actions.goto_file_tab,
            {
                desc = 'Diffview: Open the file in a new tabpage',
            },
        },
        {
            'n',
            '<leader>ggs',
            actions.toggle_stage_entry,
            { desc = 'Diffview: Stage / unstage the selected entry' },
        },
        {
            'n',
            'q',
            '<cmd>DiffviewClose<CR>',
            {
                silent = true,
                desc = 'Diffview: close',
            },
        },
        {
            'n',
            'cc',
            ':tab Git commit <CR>',
            {
                desc = 'Diffview: Open commit message with Vim Fugitive',
            },
        },
    }

    require('diffview').setup({
        keymaps = {
            view = diffview_keymaps,
            --TODO deal with my keymap conflict of <leader>e between diffview and harpoon
            file_panel = diffview_keymaps,
            file_history_panel = diffview_keymaps,
            use_icons = require('myconfig.config').nerd_font_enabled, -- requires nvim-web-devicons
        },
    })

    vim.keymap.set({ 'n' }, '<leader>gd', function()
        local diffview = nil
        for _, view in ipairs(require('diffview.lib').views) do
            ---@diagnostic disable-next-line: invisible
            if view.class.__name == 'DiffView' then
                diffview = view
                break
            end
        end

        if diffview == nil then
            require('diffview').open({})
        elseif diffview.tabpage ~= vim.api.nvim_get_current_tabpage() then
            vim.api.nvim_set_current_tabpage(diffview.tabpage)
        else
            require('diffview').close()
        end
    end, {
        desc = 'Diffview: Toggle',
    })

    vim.keymap.set({ 'n' }, '<leader>ghh', '<cmd>DiffviewFileHistory<cr>', {
        desc = 'Diffview: Open Git Repo history',
    })

    vim.keymap.set(
        { 'n' },
        '<leader>ghf',
        '<cmd>DiffviewFileHistory --follow %<cr>',
        {
            desc = 'Diffview: Open Git File history',
        }
    )

    vim.keymap.set(
        { 'v' },
        '<leader>ghl',
        "<Esc><Cmd>'<,'>DiffviewFileHistory --follow<CR>",
        {
            desc = 'Diffview: Open Git File history over selected text',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>ghl',
        '<Cmd>.DiffviewFileHistory --follow<CR>',
        {
            desc = 'Diffview: Open Git history for the line',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>ghm',
        function()
            vim.cmd(
                'DiffviewOpen '
                    .. require('myconfig.utils.misc').get_default_branch_name()
            )
        end,
        {
            desc = 'Diffview: Diff against master',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>ghM',
        function()
            vim.cmd(
                'DiffviewOpen HEAD..origin/'
                    .. require('myconfig.utils.misc').get_default_branch_name()
            )
        end,
        {
            desc = 'Diffview: Diff against origin/master',
        }
    )
end

function M.setup_gitsigns()
    require('gitsigns').setup({
        -- Disable trouble plugin for :Gitsigns setqflist and :Gitsigns setloclist
        trouble = false,
    })

    vim.keymap.set(
        { 'n' },
        '<leader>gbw',
        function() require('gitsigns').toggle_word_diff() end,
        {
            desc = 'Gitsigns: Toggle word diff',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>gbl',
        function() require('gitsigns').toggle_linehl() end,
        {
            desc = 'Gitsigns: Toggle line highlight',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>gbh',
        function() require('gitsigns').preview_hunk() end,
        {
            desc = 'Gitsigns: Preview hunk',
        }
    )
end

function M.setup_gitlinker()
    vim.keymap.set({ 'n', 'v' }, '<leader>gll', '<cmd>GitLink<cr>', {
        silent = true,
        desc = 'Git: Yank git permlink',
    })
    vim.keymap.set({ 'n', 'v' }, '<leader>glL', '<cmd>GitLink!<cr>', {
        silent = true,
        desc = 'Git: Open git permlink',
    })
    vim.keymap.set({ 'n', 'v' }, '<leader>glb', '<cmd>GitLink blame<cr>', {
        silent = true,
        desc = 'Git: Yank git blame link',
    })
    vim.keymap.set({ 'n', 'v' }, '<leader>glB', '<cmd>GitLink! blame<cr>', {
        silent = true,
        desc = 'Git: Open git blame link',
    })
    vim.keymap.set(
        { 'n', 'v' },
        '<leader>gld',
        '<cmd>GitLink default_branch<cr>',
        {
            silent = true,
            desc = 'Git: Copy default branch link',
        }
    )
    vim.keymap.set(
        { 'n', 'v' },
        '<leader>glD',
        '<cmd>GitLink! default_branch<cr>',
        {
            silent = true,
            desc = 'Git: Open default branch link',
        }
    )
    vim.keymap.set(
        { 'n', 'v' },
        '<leader>glc',
        '<cmd>GitLink current_branch<cr>',
        {
            silent = true,
            desc = 'Git: Copy current branch link',
        }
    )
    vim.keymap.set(
        { 'n', 'v' },
        '<leader>glD',
        '<cmd>GitLink! current_branch<cr>',
        {
            silent = true,
            desc = 'Git: Open current branch link',
        }
    )
end

function M.setup_git_conflict()
    require('git-conflict').setup({})

    vim.api.nvim_create_autocmd('User', {
        pattern = 'GitConflictDetected',
        callback = function()
            vim.notify('Git conflict detected in ' .. vim.fn.expand('<afile>'))
        end,
    })
end

function M.setup_mini_pick()
    -- Note filetype of picker is `minipick`
    require('mini.pick').setup({
        -- Notes
        -- - Normal mode is not supported for search bar
        -- - You can use <C-c> to exit the picker (I kindof want to replace all
        --   my `q to exit` exit keymaps with this)
        -- - `Tab` lets you toggle the preview
        --
        -- - [ ] respect file:line:column searches on file searches
        -- - [ ] labeled pickers https://github.com/nvim-mini/mini.nvim/discussions/1109
        -- - [ ] normalize file paths like my telescope picker edit override
        --       ```lua
        --          local current_cwd = vim.fs.normalize(assert(vim.uv.cwd()))
        --          local root = entry.cwd and vim.fs.normalize(entry.cwd) or nil
        --          if root == nil then root = current_cwd end
        --          root = vim.fs.normalize(root)
        --
        --          -- vim.print(string.format('root: %s', root))
        --          filename = vim.fs.normalize(filename)
        --
        --          --Note: This relative path nonsense might not be needed
        --          local relname = vim.fs.relpath(root, filename)
        --          if relname ~= nil then
        --              filename = vim.fs.normalize(vim.fs.joinpath(root, relname))
        --          end
        --
        --          --Note: since the command is normally 'edit' we need to
        --          --use a normalized absolute path so that the file name
        --          --will be a normalized path
        --          pcall(
        --              vim.cmd,
        --              string.format(
        --                  '%s %s',
        --                  command,
        --                  vim.fn.fnameescape(filename)
        --              )
        --          )
        --       ```
        --
        -- - [x] pid telescope picker for processes
        -- - [ ] add numbers to select override for quick selection
        -- - [x] hurl picker
        --
        -- Default telescope pickers converted to mini
        -- - [x] current_buffer_fuzzy_find
        -- - [x] current_buffer_tags (I don't use tags so don't need this)
        -- - [x] git_files
        -- - [x] git_commits
        -- - [x] git_branches
        -- - [x] planets (not useful)
        -- - [x] vim_options
        -- - [x] man_pages (never worked on windows)
        -- - [x] reloader (don't need this)
        -- - [x] resume
        -- - [x] grep_string
        -- - [x] fd (duplicate of find files)
        -- - [x] pickers (don't need this)
        -- - [x] find_files
        -- - [x] diagnostics
        -- - [x] registers
        -- - [x] lsp_type_definitions
        -- - [x] lsp_dynamic_workspace_symbols
        -- - [x] lsp_document_symbols
        -- - [x] lsp_implementations
        -- - [x] buffers
        -- - [x] lsp_definitions
        -- - [x] help_tags
        -- - [x] lsp_references
        -- - [x] spell_suggest
        -- - [x] oldfiles
        -- - [x] marks
        -- - [x] filetypes (I don't need this
        -- - [x] keymaps
        -- - [x] colorscheme
        -- - [x] live_grep
        -- - [x] builtin
        -- - [x] commands
        -- - [ ] loclist
        -- - [ ] quickfix
        -- - [ ] quickfixhistory
        -- - [ ] command_history
        -- - [ ] search_history
        -- - [ ] git_status
        -- - [ ] jumplist
        -- - [ ] tagstack
        -- - [ ] treesitter (mini.nvim doesn't have the node text searchable)
        -- - [ ] lsp_outgoing_calls
        -- - [ ] lsp_incoming_calls
        -- - [ ] lsp_workspace_symbols
        -- - [ ] tags
        -- - [ ] symbols
        -- - [ ] highlights
        -- - [ ] autocommands
        -- - [ ] git_bcommits
        -- - [ ] git_bcommits_range
        -- - [ ] git_stash
        --
        --
        -- Custom telescope pickers converted to mini
        -- - [x] neovim_runtime
        --   - [x] live_grep
        --   - [x] find_files
        -- - [x] neovim_data
        --   - [x] live_grep
        --   - [x] find_files
        -- - [x] neovim_plugin
        --   - [x] live_grep
        --   - [x] find_files
        -- - [x] neovim_config
        --   - [x] live_grep
        --   - [x] find_files
        -- - [x] projects
        --   - [x] projects
        -- - [x] poc
        --   - [x] poc
        -- - [x] yaml_schema
        --   - [x] yaml_schema
        -- - [x] luasnip
        --   - [x] luasnip
        --   - [x] filter_null - this actually wasn't a picker
        --   - [x] filter_description - this actually wasn't a picker
        --   - [x] get_docstring - this actually wasn't a picker
        -- - [ ] tiny-code-action
        --   - [ ] code_action
        -- - [x] csharpls_definition - skipped because this isn't really useful
        --   - [x] csharpls_definition
        -- - [x] media_files
        --   - [x] media_files
        -- - [x] skeleton
        --   - [x] live_grep
        --   - [x] find_files
        -- - [x] notes
        --   - [x] live_grep
        --   - [x] find_files
        -- - [x] harpoon
        --   - [x] harpoon

        mappings = {
            caret_left = '<Left>',
            caret_right = '<Right>',

            choose = '<CR>',
            choose_in_split = '<C-s>', -- my old telescope mapping was <A-x>
            choose_in_tabpage = '<C-t>',
            choose_in_vsplit = '<A-v>', -- remapped from <C-v>
            choose_marked = '<M-CR>',

            delete_char = '<BS>',
            delete_char_right = '<Del>',
            delete_left = '<C-u>',
            delete_word = '<C-w>',

            mark = '<C-x>',
            mark_all = '<C-a>',

            move_down = '<C-n>',
            move_start = '<C-g>',
            move_up = '<C-p>',

            paste = '<C-r>',

            --Used to be <C-Space> but that keymap doesn't work for me
            --on windows
            refine = '<M-5>',
            --Used to be <M-Space> but that keymap doesn't work for me
            --on windows
            refine_marked = '<M-6>',

            scroll_down = '<C-f>',
            scroll_left = '<C-h>',
            scroll_right = '<C-l>',
            scroll_up = '<C-b>',

            -- Note: the prompt is not a buffer so going into normal mode while
            -- typing the prompt does nothing so we don't lose anything by
            -- using <Esc> for stop
            -- Also can use <C-c> instead to exit the picker
            stop = '<Esc>',

            --Note '<C-?>` doesn't work for some reason
            toggle_info = '<S-Tab>', -- This is the help menu with keymaps
            toggle_preview = '<Tab>',

            --<C-o> lets you add globs to live_grep
            --<C-e> lets you switch method on live_grep

            --Custom mappings

            -- Map <C-q> to mark all items and send them to the quickfix list
            -- equivalent to <C-a><M-CR> which markss all matches and send them
            -- to the quickfix list
            send_to_qflist = {
                char = '<C-q>',
                func = function()
                    local pick = require('mini.pick')
                    -- Mark all matches
                    pick.default_choose_marked(pick.get_picker_matches().all)
                end,
            },

            delete_match_buffer = {
                char = '<C-d>', -- my old telescope mapping was <C-b>
                func = function()
                    local buffer_items = require('mini.pick').get_picker_items()
                    local match =
                        require('mini.pick').get_picker_matches().current
                    if buffer_items ~= nil and match and match.bufnr then
                        --Using my bufdelete (modified version of famiu/bufdelete.nvim)
                        --will preserve window layout and give me a prompt to save buffers
                        local bufnrs_deleted_map =
                            require('myconfig.bufdelete').bufdelete(match.bufnr)
                        local filtered_items = vim.tbl_filter(
                            function(item)
                                return not (
                                    item.bufnr ~= nil
                                    and bufnrs_deleted_map[item.bufnr]
                                        == true
                                )
                            end,
                            buffer_items
                        )
                        require('mini.pick').set_picker_items(filtered_items)
                    end
                end,
            },
        },
    })

    local function expandcmd(x)
        local ok, res = pcall(vim.fn.expandcmd, x)
        return ok and res or x
    end
    local function pick_command_parse_fargs(fargs)
        local name = fargs[1]
        local opts_parts =
            vim.tbl_map(expandcmd, vim.list_slice(fargs, 2, #fargs))
        local tbl_string =
            string.format('{ %s }', table.concat(opts_parts, ', '))
        local lua_load = loadstring('return ' .. tbl_string)
        if lua_load == nil then
            vim.notify(
                'Could not convert extra command arguments to table: '
                    .. tbl_string,
                vim.log.levels.ERROR
            )
            return name, nil
        end
        return name, lua_load()
    end

    --Override the Pick command so that I can have fuzzy completion
    vim.api.nvim_create_user_command('Pick', function(input)
        local name, local_opts = pick_command_parse_fargs(input.fargs)
        local f = require('mini.pick').registry[name]
        if f == nil then
            vim.notify(
                string.format(
                    'There is no picker named "%s" in registry.',
                    name
                ),
                vim.log.levels.ERROR
            )
        else
            f(local_opts)
        end
    end, {
        nargs = '+',
        complete = require('myconfig.utils.misc').make_fuzzy_completion(
            function(_, line, col)
                local prefix_from, prefix_to, _ =
                    string.find(line, '^%S+%s+(%S*)')
                if col < prefix_from or prefix_to < col then return {} end
                local candidates = vim.tbl_keys(require('mini.pick').registry)
                table.sort(candidates)
                return candidates
            end
        ),
        desc = "Pick from 'mini.pick' registry",
    })

    require('mini.extra').setup()

    local function schedule_picker_default_text(default_text)
        -- 1. Schedule setting the query so it runs right after the picker is active
        vim.schedule(function()
            if require('mini.pick').is_picker_active() then
                -- Split the string into a table of characters
                local chars = vim.split(default_text, '')
                require('mini.pick').set_picker_query(chars)
            end
        end)
    end

    vim.keymap.set({ 'n', 'v' }, '<leader>ff', function()
        local mode = vim.api.nvim_get_mode().mode
        if mode == 'v' then
            local start_pos = vim.fn.getpos('v')
            local end_pos = vim.fn.getpos('.')
            local text_lines = vim.fn.getregion(start_pos, end_pos)
            for index, text_line in ipairs(text_lines) do
                text_lines[index] = vim.fn.trim(text_line)
            end

            local text = vim.fn.join(text_lines, '')

            local root_dir = vim.fn.getcwd()
            if root_dir ~= nil then
                --escape special regex characters
                local root_dir_regex = root_dir
                root_dir_regex = string.gsub(root_dir_regex, '%(', '%%%(')
                root_dir_regex = string.gsub(root_dir_regex, '%)', '%%%)')
                root_dir_regex = string.gsub(root_dir_regex, '%.', '%%%.')
                root_dir_regex = string.gsub(root_dir_regex, '%%', '%%%%')
                root_dir_regex = string.gsub(root_dir_regex, '%+', '%%%+')
                root_dir_regex = string.gsub(root_dir_regex, '%-', '%%%-')
                root_dir_regex = string.gsub(root_dir_regex, '%*', '%%%*')
                root_dir_regex = string.gsub(root_dir_regex, '%?', '%%%?')
                root_dir_regex = string.gsub(root_dir_regex, '%[', '%%%[')
                root_dir_regex = string.gsub(root_dir_regex, '%^', '%%%^')
                root_dir_regex = string.gsub(root_dir_regex, '%$', '%%%$')

                --replace path seperators with a char-set
                root_dir_regex = string.gsub(root_dir_regex, '[\\/]+', '[\\/]+')

                text = string.gsub(text, root_dir_regex, '')
            end

            -- remove leading slashes and backslashes
            text = vim.fn.substitute(text, '^[\\/]*', '', '')

            schedule_picker_default_text(text)
        end
        require('myconfig.picker.pickers').files_picker()
    end, {
        desc = 'mini.pick: find files',
    })

    vim.keymap.set({ 'n', 'v' }, '<leader>fl', function()
        local mode = vim.api.nvim_get_mode().mode
        if mode == 'v' then
            local start_pos = vim.fn.getpos('v')
            local end_pos = vim.fn.getpos('.')
            local text_lines = vim.fn.getregion(start_pos, end_pos)

            local text = table.concat(text_lines, '\n')
            text = string.gsub(text, '\n', '')
            text = vim.trim(text)

            schedule_picker_default_text(text)
        end
        require('myconfig.picker.pickers').grep_live({})
    end, {
        desc = 'mini.pick: live_grep',
    })

    vim.keymap.set(
        { 'n' },
        '<leader>fb',
        function() require('mini.pick').builtin.buffers() end,
        {
            desc = 'mini.pick: open buffers',
        }
    )

    vim.keymap.set({ 'n', 'v' }, '<leader>fh', function()
        local mode = vim.api.nvim_get_mode().mode
        if mode == 'v' then
            local start_pos = vim.fn.getpos('v')
            local end_pos = vim.fn.getpos('.')
            local text_lines = vim.fn.getregion(start_pos, end_pos)

            local text = table.concat(text_lines, '\n')
            text = string.gsub(text, '\n', '')
            text = vim.trim(text)

            schedule_picker_default_text(text)
        end
        require('mini.pick').builtin.help({})
    end, {
        desc = 'mini.pick: help tags',
    })

    vim.keymap.set(
        { 'n' },
        '<leader>fk',
        function() require('mini.extra').pickers.keymaps() end,
        {
            desc = 'mini.pick: keymaps',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fr',
        function() require('mini.pick').builtin.resume() end,
        {
            desc = 'mini.pick: resume',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fgd',
        function() require('mini.extra').pickers.lsp({ scope = 'definition' }) end,
        {
            desc = 'mini.pick: LSP definition',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fgi',
        function()
            require('mini.extra').pickers.lsp({ scope = 'implementation' })
        end,
        {
            desc = 'mini.pick: LSP implementation',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>fgo',
        function()
            require('mini.extra').pickers.lsp({ scope = 'type_definition' })
        end,
        {
            desc = 'mini.pick: LSP type definition',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>fgrr',
        function() require('mini.extra').pickers.lsp({ scope = 'references' }) end,
        {
            desc = 'mini.pick: LSP references',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fm',
        function() require('mini.extra').pickers.marks() end,
        {
            desc = 'mini.pick: marks',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>fo',
        function() require('mini.extra').pickers.oldfiles() end,
        {
            desc = 'mini.pick: old files',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fc',
        function() require('mini.extra').pickers.git_hunks() end,
        {
            desc = 'mini.pick:: git hunks',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fe',
        function() require('myconfig.picker.pickers').harpoon_picker() end,
        {
            desc = 'mini.pick: harpoon',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fzp',
        function() require('myconfig.picker.pickers').projects_picker() end,
        {
            desc = 'mini.pick: find project directory',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fzc',
        function() require('myconfig.picker.pickers').pocs_picker() end,
        {
            desc = 'mini.pick: find poc directory',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fnf',
        function() require('myconfig.picker.pickers').notes_files_picker() end,
        {
            desc = 'mini.pick: find files in note directory ',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>fng',
        function() require('myconfig.picker.pickers').notes_grep_picker() end,
        {
            desc = 'mini.pick: grep files in note directory ',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fzz',
        function()
            require('myconfig.picker.pickers').skeleton_find_files_picker()
        end,
        {
            desc = 'mini.pick: find skeletons (file templates) ',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>fs',
        function() require('myconfig.picker.pickers').luasnip_picker() end,
        {
            desc = 'mini.pick Luasnip: Select a snippet',
        }
    )

    require('mini.pick').registry.harpoon =
        require('myconfig.picker.pickers').harpoon_picker

    require('mini.pick').registry.projects =
        require('myconfig.picker.pickers').projects_picker

    require('mini.pick').registry.poc =
        require('myconfig.picker.pickers').pocs_picker

    require('mini.pick').registry.notes_find_files =
        require('myconfig.picker.pickers').notes_files_picker
    require('mini.pick').registry.notes_live_grep =
        require('myconfig.picker.pickers').notes_grep_picker

    require('mini.pick').registry.neovim_config_find_files =
        require('myconfig.picker.pickers').neovim_config_find_files_picker
    require('mini.pick').registry.neovim_config_live_grep =
        require('myconfig.picker.pickers').neovim_config_grep_files_picker

    require('mini.pick').registry.skeleton_find_files =
        require('myconfig.picker.pickers').skeleton_find_files_picker
    require('mini.pick').registry.skeleton_live_grep =
        require('myconfig.picker.pickers').skeleton_grep_files_picker

    require('mini.pick').registry.neovim_data_find_files =
        require('myconfig.picker.pickers').neovim_data_find_files
    require('mini.pick').registry.neovim_data_live_grep =
        require('myconfig.picker.pickers').neovim_data_live_grep

    require('mini.pick').registry.neovim_plugin_find_files =
        require('myconfig.picker.pickers').neovim_plugin_find_files
    require('mini.pick').registry.neovim_plugin_find_dir =
        require('myconfig.picker.pickers').neovim_plugin_find_dir
    require('mini.pick').registry.neovim_plugin_live_grep =
        require('myconfig.picker.pickers').neovim_plugin_live_grep

    require('mini.pick').registry.neovim_runtime_find_files =
        require('myconfig.picker.pickers').neovim_runtime_find_files
    require('mini.pick').registry.neovim_runtime_live_grep =
        require('myconfig.picker.pickers').neovim_runtime_live_grep

    require('mini.pick').registry.yaml_schema =
        require('myconfig.picker.pickers').yaml_schema

    require('mini.pick').registry.luasnip =
        require('myconfig.picker.pickers').luasnip_picker

    require('mini.pick').registry.media_files =
        require('myconfig.picker.pickers').media_files

    require('mini.pick').registry.hurl_files_picker =
        require('myconfig.picker.pickers').hurl_files_picker
    require('mini.pick').registry.env_files_picker =
        require('myconfig.picker.pickers').env_files_picker
end
function M.setup_render_markdown()
    if config.load_markdown_preview_plugins then
        require('render-markdown').setup({
            enabled = config.enable_render_markdown,
        })
    end
end

function M.setup_profile_nvim()
    vim.keymap.set({ 'n' }, '<f6>', function()
        -- To create a flame graph from the profile.json file
        -- first convert it to the proper format for FlameGraph
        -- with the command `python ./cli-tools/stackcollapse-chrome-tracing/stackcollapse-chrome-tracing.py profile.json > profile.log`
        -- where stackcollapse-chrome-tracing.py is a python file in my config repo
        --
        -- Then use flamegraph <path to build folder>/inferno-flamegraph.exe profile.log > flame.svg
        -- Note: I had to build flamegraph from source from the repo https://github.com/jonhoo/inferno
        local prof = require('profile')
        if prof.is_recording() then
            prof.stop()
            vim.ui.input({
                prompt = 'Save profile to:',
                completion = 'file',
                default = 'profile.json',
            }, function(filename)
                if filename then
                    prof.export(filename)
                    vim.notify(string.format('Wrote %s', filename))
                end
            end)
        else
            prof.start('*')
        end
    end, { desc = 'Profile.nvim: Start/Stop profiling' })
end

function M.setup_undotree()
    if vim.fn.has('win32') == 1 then vim.g.undotree_DiffCommand = 'FC' end

    vim.keymap.set({ 'n' }, '<leader>u', vim.cmd.UndotreeToggle, {
        desc = 'Undotree: Toggle Undotree',
    })
end

function M.setup_multicursor_nivm()
    local mc = require('multicursor-nvim')

    mc.setup()

    vim.keymap.set(
        { 'n', 'x' },
        '<up>',
        function() mc.addCursor('k') end,
        { desc = 'Custom Multicursor: Add cursor above' }
    )

    vim.keymap.set(
        { 'n', 'x' },
        '<down>',
        function() mc.addCursor('j') end,
        { desc = 'Custom Multicursor: Add cursor below' }
    )

    vim.keymap.set('n', '<c-leftmouse>', mc.handleMouse, {
        desc = 'Custom Multicursor: Add a cursor with the mouse.',
    })

    vim.keymap.set('x', '<leader>ws', mc.splitCursors, {
        desc = 'Custom Multicursor: Split visual slection by regex',
    })

    vim.keymap.set('x', '<leader>wm', mc.matchCursors, {
        desc = 'Custom Multicursor: Add new cursors to visual selection by regex.',
    })

    vim.keymap.set('x', '<leader>wt', function() mc.transposeCursors(1) end, {
        desc = 'Custom Multicursor: Transpose cursors (Rotate visual selection contents.)',
    })
    vim.keymap.set('x', '<leader>wT', function() mc.transposeCursors(-1) end, {
        desc = 'Custom Multicursor: Transpose cursors (reverse rotate visual selection contents.)',
    })

    vim.keymap.set('x', '<leader>wi', mc.insertVisual, {
        desc = 'Custom Multicursor: Add cursor to beginning of each line of visual selection and enter insert mode with "I"',
    })
    vim.keymap.set('x', '<leader>wa', mc.appendVisual, {
        desc = 'Custom Multicursor: Add cursor to end of each line of visual selection and enter insert mode with "A"',
    })

    vim.keymap.set({ 'n', 'x' }, '<leader><c-q>', function()
        if mc.cursorsEnabled() then
            -- Stop other cursors from moving.
            -- This allows you to reposition the main cursor.
            mc.disableCursors()
        else
            mc.addCursor()
        end
    end, {
        desc = 'Custom Multicursor: Either disable cursors (for repositioning main cursor) or add cursor.',
    })

    vim.keymap.set({ 'n', 'x' }, '<leader>w<c-q>', mc.duplicateCursors, {
        desc = 'Custom Multicursor: Clone every cursor and disable the originals.',
    })

    vim.keymap.set('n', '<leader>wgv', mc.restoreCursors, {
        desc = 'Custom Multicursor: restore multicursor.',
    })

    vim.keymap.set('n', '<leader>wga', mc.addCursorOperator, {
        desc = 'Custom Multicursor: Pressing `gaip` will add a cursor on each line of a paragraph.',
    })

    vim.keymap.set({ 'n', 'x' }, '<leader>A', mc.matchAllAddCursors, {
        desc = 'Custom Multicursor: Add a cursor for all matches of cursor word/selection in the document.',
    })

    vim.keymap.set({ 'n', 'x' }, '<leader>wg<c-a>', mc.sequenceIncrement, {
        desc = 'Custom Multicursor: Increment sequences, treaing all cursors as one sequence.',
    })
    vim.keymap.set({ 'n', 'x' }, '<leader>wg<c-x>', mc.sequenceDecrement, {
        desc = 'Custom Multicursor: Decrement sequences, treaing all cursors as one sequence.',
    })

    vim.keymap.set('n', '<leader>w/n', function() mc.searchAddCursor(1) end, {
        desc = 'Custom Multicursor: Add a cursor and jump to the next search result.',
    })
    vim.keymap.set('n', '<leader>w/N', function() mc.searchAddCursor(-1) end, {
        desc = 'Custom Multicursor: Add a cursor and jump to the previous search result.',
    })

    vim.keymap.set('n', '<leader>w/s', function() mc.searchSkipCursor(1) end, {
        desc = 'Custom Multicursor: Jump to the next search result without adding a cursor.',
    })
    vim.keymap.set('n', '<leader>w/S', function() mc.searchSkipCursor(-1) end, {
        desc = 'Custom Multicursor: Jump to the previous search result without adding a cursor.',
    })

    vim.keymap.set('n', '<leader>w/A', mc.searchAllAddCursors, {
        desc = 'Custom Multicursor: Add a cursor to every search result in the buffer.',
    })

    vim.keymap.set('n', '<leader>w/A', mc.searchAllAddCursors, {
        desc = 'Custom Multicursor: Add a cursor to every search result in the buffer.',
    })

    vim.keymap.set(
        { 'n', 'x' },
        ']wd',
        function() mc.diagnosticAddCursor(1) end,
        {
            desc = 'Custom Multicursor: Add  new cursor for next diagnostics.',
        }
    )
    vim.keymap.set(
        { 'n', 'x' },
        '[wd',
        function() mc.diagnosticAddCursor(-1) end,
        {
            desc = 'Custom Multicursor: Add new cursor for previous diagnostics.',
        }
    )
    vim.keymap.set(
        { 'n', 'x' },
        ']ws',
        function() mc.diagnosticSkipCursor(1) end,
        {
            desc = 'Custom Multicursor: Skip adding a new cursor for next diagnostics.',
        }
    )
    vim.keymap.set(
        { 'n', 'x' },
        '[wS',
        function() mc.diagnosticSkipCursor(-1) end,
        {
            desc = 'Custom Multicursor: Skip adding a new cursor for previous diagnostics.',
        }
    )

    vim.keymap.set({ 'n', 'x' }, '<leader>wmd', function()
        -- See `:h vim.diagnostic.GetOpts`.
        mc.diagnosticMatchCursors({
            severity = vim.diagnostic.severity.ERROR,
        })
    end, {
        desc = 'Custom Multicursor: Press `mdip` to add a cursor for every error diagnostic in the range `ip`.',
    })

    vim.keymap.set({ 'n', 'x' }, '<leader>wx', mc.deleteCursor, {
        desc = 'Custom Multicursor: delete main cursor',
    })

    mc.addKeymapLayer(function(layerSet)
        -- Select a different cursor as the main one. (Rotate the main cursor.)
        layerSet(
            { 'n', 'v' },
            '<left>',
            mc.nextCursor,
            { desc = 'Custom Multicursor: Cycle main cursor left.' }
        )
        layerSet(
            { 'n', 'v' },
            '<right>',
            mc.prevCursor,
            { desc = 'Custom Multicursor: Cycle main cursor right.' }
        )

        -- Enable and clear cursors using escape.
        layerSet('n', '<esc>', function()
            if not mc.cursorsEnabled() then
                mc.enableCursors()
            else
                mc.clearCursors()
            end
        end, {
            desc = 'Custom Multicursor: Re-enable multi cursors or clear cursors',
        })

        -- Add a cursor and jump to the next word under cursor.
        layerSet({ 'n', 'x' }, '<c-n>', function() mc.addCursor('*') end, {
            desc = 'Custom Multicursor: Add cursor and jump to next word under cursor.',
        })

        -- Jump to the next word under cursor but do not add a cursor.
        layerSet({ 'n', 'x' }, '<c-s>', function() mc.skipCursor('*') end, {
            desc = 'Custom Multicursor: Jump to next word under cursor but do not add a cursor.',
        })
    end)

    -- Customize how cursors look.
    vim.api.nvim_set_hl(0, 'MultiCursorCursor', { reverse = true })
    vim.api.nvim_set_hl(0, 'MultiCursorVisual', { link = 'Visual' })
    vim.api.nvim_set_hl(0, 'MultiCursorSign', { link = 'SignColumn' })
    vim.api.nvim_set_hl(0, 'MultiCursorMatchPreview', { link = 'Search' })
    vim.api.nvim_set_hl(0, 'MultiCursorDisabledCursor', { reverse = true })
    vim.api.nvim_set_hl(0, 'MultiCursorDisabledVisual', { link = 'Visual' })
    vim.api.nvim_set_hl(0, 'MultiCursorDisabledSign', { link = 'SignColumn' })
end

function M.setup_nvim_treesitter()
    -- Uncomment line below if I'm having issues with treesitter and can't remember where parsers are located
    -- require('myconfig.treesitter').print_important_paths_for_debuging_treesitter()

    require('myconfig.treesitter').set_jsonc_parser_to_be_json_parser()

    -- Make sure we are not running in headless or embedded mode
    local is_ui_visible = #vim.api.nvim_list_uis() > 0
    if is_ui_visible then
        local ensure_installed = config.treesiter_ensure_installed
        require('myconfig.treesitter').prompt_install_missing_and_update(
            ensure_installed
        )
    end
end

function M.setup_nvim_treesitter_context()
    require('treesitter-context').setup({
        enable = true, -- Enable this plugin (Can be enabled/disabled later via commands)
        multiwindow = false, -- Enable multiwindow support.
        max_lines = 0, -- How many lines the window should span. Values <= 0 mean no limit.
        min_window_height = 0, -- Minimum editor window height to enable context. Values <= 0 mean no limit.
        line_numbers = true,
        multiline_threshold = 20, -- Maximum number of lines to show for a single context
        trim_scope = 'outer', -- Which context lines to discard if `max_lines` is exceeded. Choices: 'inner', 'outer'
        mode = 'cursor', -- Line used to calculate context. Choices: 'cursor', 'topline'
        -- Separator between context and content. Should be a single character string, like '-'.
        -- When separator is set, the context will only show up when there are at least 2 lines above cursorline.
        separator = nil,
        zindex = 20, -- The Z-index of the context window
        on_attach = nil, -- (fun(buf: integer): boolean) return false to disable attaching
    })
end

function M.setup_treesj()
    -- local lang_utils = require('treesj.langs.utils')
    local opts = {
        use_default_keymaps = false,
        ---@type number If line after join will be longer than max value, node will not be formatted
        max_join_length = 2000,
        langs = {
            -- TODO Try new default c_sharp config. Remove this comment if it works well
            -- c_sharp = {
            --     argument_list = lang_utils.set_preset_for_args(),
            --     initializer_expression = lang_utils.set_preset_for_dict(),
            --     formal_parameters = lang_utils.set_preset_for_args(),
            --     block = lang_utils.set_preset_for_statement(),
            --     constructor_body = lang_utils.set_preset_for_statement(),
            --     array_initializer = lang_utils.set_preset_for_list(),
            --     annotation_argument_list = lang_utils.set_preset_for_args(),
            --     enum_body = lang_utils.set_preset_for_dict(),
            --     enum_declaration = {
            --         target_nodes = { 'enum_body' },
            --     },
            --     if_statement = {
            --         target_nodes = { 'block' },
            --     },
            --     annotation = {
            --         target_nodes = { 'annotation_argument_list' },
            --     },
            --     method_declaration = {
            --         target_nodes = { 'block' },
            --     },
            --     object_creation_expression = {
            --         target_nodes = { 'initializer_expression' },
            --     },
            --     variable_declarator = {
            --         target_nodes = { 'array_initializer' },
            --     },
            --     constructor_declaration = {
            --         target_nodes = { 'constructor_body' },
            --     },
            --     element_binding_expression = lang_utils.set_preset_for_list(),
            -- },
        },
    }
    require('treesj').setup(opts)

    vim.keymap.set(
        { 'n' },
        '<leader>vtt',
        function() require('treesj').toggle() end,
        {
            desc = 'treesj: Toggle splitting and joining treesitter node',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>vtj',
        function() require('treesj').join() end,
        {
            desc = 'treesj: Joining treesitter node',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>vts',
        function() require('treesj').split() end,
        {
            desc = 'treesj: Split treesitter node',
        }
    )
end

function M.setup_nvim_treesitter_textobjects()
    require('nvim-treesitter-textobjects').setup({
        select = {
            -- Automatically jump forward to textobj, similar to targets.vim
            lookahead = true,
            -- You can choose the select mode (default is charwise 'v')
            --
            -- Can also be a function which gets passed a table with the keys
            -- * query_string: eg '@function.inner'
            -- * method: eg 'v' or 'o'
            -- and should return the mode ('v', 'V', or '<c-v>') or a table
            -- mapping query_strings to modes.
            -- selection_modes = {
            --     ['@parameter.outer'] = 'v', -- charwise
            --     ['@function.outer'] = 'V', -- linewise
            --     ['@class.outer'] = '<c-v>', -- blockwise
            -- },
            -- If you set this to `true` (default is `false`) then any textobject is
            -- extended to include preceding or succeeding whitespace. Succeeding
            -- whitespace has priority in order to act similarly to eg the built-in
            -- `ap`.
            --
            -- Can also be a function which gets passed a table with the keys
            -- * query_string: eg '@function.inner'
            -- * selection_mode: eg 'v'
            -- and should return true of false
            include_surrounding_whitespace = false,
        },
    })
end

function M.setup_substitute_nvim()
    require('substitute').setup({
        on_substitute = nil,
        yank_substituted_text = false,
        preserve_cursor_position = false,
        modifiers = nil,
        highlight_substituted_text = {
            enabled = true,
            timer = 500,
        },
        range = {
            prefix = 's',
            prompt_current_text = false,
            confirm = false,
            complete_word = false,
            subject = nil,
            range = nil,
            suffix = '',
            auto_apply = false,
            cursor_position = 'end',
        },
        exchange = {
            motion = false,
            use_esc_to_cancel = true,
            preserve_cursor_position = false,
        },
    })

    vim.keymap.set(
        { 'n' },
        '<leader>s',
        function() require('substitute').operator() end,
        {
            desc = 'Substitute: operator',
        }
    )

    vim.keymap.set(
        { 'n' },
        '<leader>ss',
        function() require('substitute').line() end,
        {
            desc = 'Substitute: line',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>S',
        function() require('substitute').eol() end,
        {
            desc = 'Substitute: eol',
        }
    )
    vim.keymap.set(
        { 'x' },
        '<leader>s',
        function() require('substitute').visual() end,
        {
            desc = 'Substitute: visual',
        }
    )
end

function M.setup_coerce()
    require('coerce').setup({
        cases = require('coerce').default_cases,
    })
    vim.keymap.set(
        'n',
        '<leader>vrr',
        '<Plug>(coerce-normal)',
        { desc = 'Coerce: word' }
    )
    vim.keymap.set(
        'n',
        '<leader>vrl',
        '<Plug>(coerce-normal-no-lsp)',
        { desc = 'Coerce: word (no LSP)' }
    )
    vim.keymap.set(
        'n',
        '<leader>vrm',
        '<Plug>(coerce-motion)',
        { desc = 'Coerce: motion' }
    )
    vim.keymap.set(
        'x',
        '<leader>vrr',
        '<Plug>(coerce-visual)',
        { desc = 'Coerce: visual' }
    )

    local wk = require('which-key')
    local wke = require('coerce.keymaps').which_key_expand
    -- Note don't forget to update this if I change the mapping namespaces
    wk.add({
        {
            '<leader>vr',
            group = 'Coerce keymaps',
            mode = { 'n', 'x' },
        },
        {
            '<leader>vrr',
            group = '+Coerce word',
            expand = wke.normal_mode,
            mode = 'n',
        },
        {
            '<leader>vrl',
            group = '+Coerce word (no LSP)',
            expand = wke.normal_no_lsp_mode,
            mode = 'n',
        },
        {
            '<leader>vrm',
            group = '+Coerce motion',
            expand = wke.motion_mode,
            mode = 'n',
        },
        {
            '<leader>vrr',
            group = '+Coerce visual',
            expand = wke.visual_mode,
            mode = 'x',
        },
    })
end
function M.setup_neotest()
    ---@type neotest-vstest.Config
    vim.g.neotest_vstest = {
        -- Path to dotnet sdk path.
        -- Used in cases where the sdk path cannot be auto discovered.
        -- sdk_path = '/usr/local/dotnet/sdk/9.0.101/',
        sdk_path = 'C:\\Program Files\\dotnet\\sdk',
        -- table is passed directly to DAP when debugging tests.
        dap_settings = {
            type = 'netcoredbg',
        },
        -- If multiple solutions exists the adapter will ask you to choose one.
        -- If you have a different heuristic for choosing a solution you can provide a function here.
        -- solution_selector = function(solutions)
        --     return nil -- return the solution you want to use or nil to let the adapter choose.
        -- end,
        -- If multiple .runsettings/testconfig.json files are present in the test project directory
        -- you will be given the choice of file to use when setting up the adapter.
        -- Or you can provide a function here
        -- default nil to select from all files in project directory
        -- settings_selector = function(project_dir)
        --     return nil -- return the .runsettings/testconfig.json file you want to use or let the adapter choose
        -- end,
        build_opts = {
            -- Arguments that will be added to all `dotnet build` and `dotnet msbuild` commands
            additional_args = {},
        },
        -- If project contains directories which are not supposed to be searched for solution files
        discovery_directory_filter = function(search_path)
            -- ignore hidden directories
            return search_path:match('/%.')
        end,
        timeout_ms = 30 * 5 * 1000, -- number of milliseconds to wait before timeout while communicating with adapter client
    }

    require('neotest').setup({
        dap = false, --I will manually enable so that dap can be lazy loaded
        -- putting custom consumers here is need to properly initialize
        -- the consumer and adds it to the neotest metatable so that
        -- custom consumers can be used like `require('neotest').myoutput.open()`
        --
        -- Note: it does not add them to the Neotest user command
        -- but monkey patching could be used to replace some sub-commands
        consumers = {
            ---@param client neotest.Client
            ---@return table
            myoutput = function(client)
                return require('neotest.consumers.myoutput')(client)
            end,
            ---@param client neotest.Client
            ---@return table
            myoutput_panel = function(client)
                return require('neotest.consumers.myoutput_panel')(client)
            end,
            ---@param client neotest.Client
            ---@return table
            myquickfix = function(client)
                return require('neotest.consumers.myquickfix')(client)
            end,
        },
        custom_consumer_config = {
            myquickfix = {
                open = true,
                problem_matcher = {
                    pattern = {
                        -- "vim_regexp": "^%s+at%s(.*)%sin%s(.+%.cs):line%s([0-9]+)%s*$",
                        regexp = '^\\s+at\\s(.*)\\sin\\s(.+\\.cs):line\\s([0-9]+)\\s*$',
                        message = 1,
                        file = 2,
                        line = 3,
                    },
                },
            },
        },
        quickfix = {
            --disabling default quickfix consumer because I'm going to use my own
            enabled = false,
        },
        adapters = {
            require('neotest-python')({
                dap = { justMyCode = false },
            }),
            require('neotest-vstest'),
        },
        icons = {
            child_indent = get_icon('neotest_child_indent'),
            child_prefix = get_icon('neotest_child_prefix'),
            collapsed = get_icon('neotest_collapsed'),
            expanded = get_icon('neotest_expanded'),
            failed = get_icon('neotest_failed'),
            final_child_indent = get_icon('neotest_final_child_indent'),
            final_child_prefix = get_icon('neotest_final_child_prefix'),
            non_collapsible = get_icon('neotest_non_collapsible'),
            notify = get_icon('neotest_notify'),
            passed = get_icon('neotest_passed'),
            running = get_icon('neotest_running'),
            skipped = get_icon('neotest_skipped'),
            unknown = get_icon('neotest_unknown'),
            watching = get_icon('neotest_watching'),
        },
    })

    vim.keymap.set(
        { 'n' },
        '<leader>tr',
        function()
            require('neotest').run.run({
                suite = false,
            })
        end,
        {
            desc = 'Neotest: Run the nearest test',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>tc',
        function()
            require('neotest').run.run({
                vim.fn.expand('%'),
                suite = false,
            })
        end,
        {
            desc = 'Neotest: Run the current file',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>tm',
        function()
            require('neotest').run.run({
                vim.fn.getcwd(),
                suite = false,
            })
        end,
        {
            desc = 'Neotest: Run all tests in cwd',
        }
    )
    vim.keymap.set({ 'n' }, '<leader>td', function()
        require('myconfig.dap').shellslash_hack()
        require('neotest').run.run({
            strategy = 'dap',
            suite = false,
        })
    end, {
        desc = 'Neotest: Debug the nearest test',
    })
    vim.keymap.set(
        { 'n' },
        '<leader>tq',
        function() require('neotest').run.stop() end,
        {
            desc = 'Neotest: Stop the nearest test',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>ta',
        function() require('neotest').run.attach() end,
        {
            desc = 'Neotest: Attach to the nearest test',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>ts',
        function() require('neotest').summary.toggle() end,
        {
            desc = 'Neotest: Toggle Summary',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>tp',
        ---@diagnostic disable-next-line: undefined-field
        function() require('neotest').myoutput_panel.toggle() end,
        {
            desc = 'Neotest: toggle output-panel',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>to',
        ---@diagnostic disable-next-line: undefined-field
        function() require('neotest').myoutput.open() end,
        {
            desc = 'Neotest: toggle output floating window',
        }
    )
end

function M.setup_nvim_dap()
    local dap = require('dap')
    require('overseer').enable_dap()

    --Adapters
    dap.adapters.codelldb = {
        type = 'server',
        port = '${port}',
        executable = {
            command = require('myconfig.utils.path').get_mason_tool_path(
                'codelldb'
            ),
            args = { '--port', '${port}' },

            -- On windows you may have to uncomment this:
            -- detached = false,
        },
    }
    dap.adapters.executable = {
        type = 'executable',
        command = require('myconfig.utils.path').get_mason_tool_path(
            'codelldb'
        ),
        name = 'lldb1',
        host = '127.0.0.1',
        port = 13000,
    }

    --Things that make dotnet debugging work
    --```csproj
    -- <Project Sdk="Microsoft.NET.Sdk">
    --   <PropertyGroup>
    --     <OutputType>Exe</OutputType>
    --     <TargetFramework>net8.0</TargetFramework>
    --     <ImplicitUsings>enable</ImplicitUsings>
    --     <Nullable>enable</Nullable>
    --     <DebugSymbols>true</DebugSymbols>
    --     <DebugType>portable</DebugType>
    --   </PropertyGroup>
    -- </Project>
    -- ```
    --
    -- DebugType must be set to portable
    --
    -- Then set the vim option `set noshellslash` setting it in the dap.configurations.cs.program function was the most consistent
    -- maybe it is getting overwritten somewhere else in my config
    --
    -- Then directly use the netcoredbg.exe not the netcoredbg.cmd that mason downloads
    dap.adapters.coreclr = {
        type = 'executable',
        command = require('myconfig.utils.path').get_mason_tool_netcoredbg_path(),
        args = { '--interpreter=vscode' },
        options = {
            --https://github.com/Wiebesiek/ZeoVim
            detached = false, -- Will put the output in the REPL. #CloseEnough
        },
    }

    -- Neotest Test runner looks at this table
    dap.adapters.netcoredbg = {
        type = 'executable',
        command = require('myconfig.utils.path').get_mason_tool_netcoredbg_path(),
        args = { '--interpreter=vscode' },
        options = {
            --https://github.com/Wiebesiek/ZeoVim
            detached = false, -- Will put the output in the REPL. #CloseEnough
        },
    }

    --configurations
    dap.configurations.rust = {
        {
            name = 'codelldb: Launch file',
            type = 'codelldb',
            request = 'launch',
            program = require('myconfig.dap').input_executable,
            cwd = '${workspaceFolder}',
            stopOnEntry = false,
        },
    }

    dap.configurations.cs = {
        {
            type = 'coreclr',
            name = 'netcoredbg: build and launch',
            request = 'launch',
            program = require('myconfig.dap').dotnet_build_and_pick_executable,
        },
        {
            type = 'coreclr',
            name = 'netcoredbg: launch (fuzzy pick executable)',
            request = 'launch',
            console = 'integratedTerminal',
            program = function()
                require('myconfig.dap').shellslash_hack()
                local exe =
                    require('myconfig.picker.pickers').executable_picker()
                exe = vim.fn.fnamemodify(exe, ':p')
                return exe
            end,
        },
        {
            type = 'coreclr',
            name = 'netcoredbg: launch via input',
            request = 'launch',
            program = require('myconfig.dap').input_executable,
        },
        {
            type = 'coreclr',
            name = 'netcoredbg: attach (fuzzy pick process)',
            request = 'attach',
            processId = require('myconfig.picker.pickers').process_picker,
        },
        --TODO - possibly useful snippet to automatically find the dll
        --https://www.reddit.com/r/csharp/comments/15ktebq/comment/ks2dvb0/?utm_source=share&utm_medium=web3x&utm_name=web3xcss&utm_term=1&utm_content=share_button
        -- local dir = vim.loop.cwd() .. '/' .. vim.fn.glob 'bin/Debug/net*/linux-x64/'
        -- local name = dir .. vim.fn.glob('*.csproj'):gsub('%.csproj$', '.dll')
        -- if not exists(name) then os.execute 'dotnet build -r linux-x64' end
        -- return name
    }

    dap.configurations.fsharp = {
        {
            type = 'coreclr',
            name = 'netcoredbg: launch',
            request = 'launch',
            program = require('myconfig.dap').dotnet_build_and_pick_executable,
        },
    }

    vim.keymap.set(
        { 'n' },
        '<leader>xb',
        function() require('dap').toggle_breakpoint() end,
        {
            desc = 'Debug: Add Breakpoint',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xB',
        function()
            require('dap').set_breakpoint(
                vim.fn.input('Breakpoint condition: ')
            )
        end,
        {
            desc = 'Debug: Breakpoint Condition',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xc',
        function() require('dap').continue() end,
        {
            desc = 'Debug: Start/Continue Debugger',
        }
    )

    -- TODO comment this
    -- vim.keymap.set({ 'n' }, '<leader>xa', function()
    --     require('dap').continue({
    --         ---From https://github.com/LazyVim/LazyVim/blob/2c37492461bf6af09a3e940f8b3ea0a123608bfd/lua/lazyvim/plugins/extras/dap/core.lua#L1C1-L17C4
    --         ---I haven't tested this yet. TODO remove this note once I have tried this out
    --         ---@type fun(before_args: {type?:string, args?:string[]|fun():string[]?}):any
    --         before = function(before_args)
    --             local args = type(before_args.args) == 'function'
    --                     and (before_args.args() or {})
    --                 or before_args.args
    --                 or {} --[[@as string[] | string ]]
    --             local args_str = type(args) == 'table'
    --                     and table.concat(args, ' ')
    --                 or args --[[@as string]]
    --
    --             before_args = vim.deepcopy(before_args)
    --             ---@cast args string[]
    --             before_args.args = function()
    --                 local new_args =
    --                     vim.fn.expand(vim.fn.input('Run with args: ', args_str)) --[[@as string]]
    --                 if before_args.type and before_args.type == 'java' then
    --                     ---@diagnostic disable-next-line: return-type-mismatch
    --                     return new_args
    --                 end
    --                 return require('dap.utils').splitstr(new_args)
    --             end
    --             return before_args
    --         end,
    --     })
    -- end, {
    --     desc = 'Debug: Run with Args',
    -- })

    vim.keymap.set(
        { 'n' },
        '<leader>xC',
        function() require('dap').run_to_cursor() end,
        {
            desc = 'Debug: Run to Cursor',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xt',
        function() require('dap').terminate() end,
        {
            desc = 'Debug: Terminate Debugger',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xg',
        function() require('dap').goto_() end,
        {
            desc = 'Debug: Go to line (no execute)',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xi',
        function() require('dap').step_into() end,
        {
            desc = 'Debug: Step Into',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xj',
        function() require('dap').down() end,
        {
            desc = 'Debug: Down',
        }
    )
    vim.keymap.set({ 'n' }, '<leader>xk', function() require('dap').up() end, {
        desc = 'Debug: Up',
    })
    vim.keymap.set(
        { 'n' },
        '<leader>xl',
        function() require('dap').run_last() end,
        {
            desc = 'Debug: Run Last',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xo',
        function() require('dap').step_out() end,
        {
            desc = 'Debug: Step Out',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xO',
        function() require('dap').step_over() end,
        {
            desc = 'Debug: Step Over',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xp',
        function() require('dap').pause() end,
        {
            desc = 'Debug: Pause',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xr',
        function() require('dap').repl.toggle() end,
        {
            desc = 'Debug: Toggle REPL',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xs',
        function() require('dap').session() end,
        {
            desc = 'Debug: Session',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xt',
        function() require('dap').terminate() end,
        {
            desc = 'Debug: Terminate',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xw',
        function() require('dap.ui.widgets').hover() end,
        {
            desc = 'Debug: Widgets',
        }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>xf',
        function() require('dap').focus_frame() end,
        {
            desc = 'Debug: Focus Frame',
        }
    )
end

function M.setup_nvim_dap_ui()
    require('dapui').setup({
        controls = {
            icons = {
                pause = get_icon('debug_pause'),
                play = get_icon('debug_play'),
                step_into = get_icon('debug_step_into'),
                step_over = get_icon('debug_step_over'),
                step_out = get_icon('debug_step_out'),
                step_back = get_icon('debug_step_back'),
                run_last = get_icon('debug_run_last'),
                terminate = get_icon('debug_terminate'),
                disconnect = get_icon('debug_disconnect'),
            },
        },
    })
    local listener = require('dap').listeners
    listener.after.event_initialized['dapui_config'] = function()
        require('dapui').open()
    end

    vim.keymap.set(
        { 'n' },
        '<leader>xu',
        function() require('dapui').toggle() end,
        { desc = 'Debug: Toggle debugger UI' }
    )

    vim.keymap.set(
        { 'n', 'v' },
        '<leader>xe',
        function() require('dapui').eval() end,
        { desc = 'Debug: Eval' }
    )
end

function M.setup_nvim_dap_python()
    local function find_venv_python_executable(venv_dir)
        local candidates = {
            vim.fn.has('unix') == 1
                and vim.fs.joinpath(venv_dir, 'bin', 'python'),
            -- MSYS2
            vim.fn.has('win32') == 1
                and vim.fs.joinpath(venv_dir, 'bin', 'python.exe'),
            -- Stock Windows
            vim.fn.has('win32') == 1
                and vim.fs.joinpath(venv_dir, 'Scripts', 'python.exe'),
        }

        for _, candidate in ipairs(candidates) do
            if
                candidate
                and vim.fn.executable(vim.fs.normalize(candidate)) == 1
            then
                return candidate
            end
        end
        return nil
    end
    -- configures debugpy
    -- uses the debugypy installation by mason
    local data_path = vim.fn.stdpath('data')
    if data_path == nil then
        error('data path was nil but a string was expected')
    elseif type(data_path) == 'table' then
        error('data path was an array but a string was expected')
    end

    local venv_path =
        vim.fs.joinpath(data_path, 'mason', 'packages', 'debugby', 'venv')
    local debugpyPythonPath = find_venv_python_executable(venv_path)
    require('dap-python').setup(debugpyPythonPath, {})
end

function M.setup_quarto()
    require('quarto').setup({
        codeRunner = {
            enabled = true,
            default_method = 'molten', -- "molten", "slime", "iron" or <function>
            ft_runners = {
                -- filetype to runner, ie. `{ python = "molten" }`.
            },
            -- Takes precedence over `default_method`
            never_run = { 'yaml' }, -- filetypes which are never sent to a code runner
        },
    })
end

function M.setup_molten_nvim()
    require('myconfig.notebook.notebook').setup_python_remote_plugin()
    require('myconfig.notebook.notebook').setup_keymaps()
    require('myconfig.notebook.jupytext').setup()
    -- vim.g.molten_auto_open_output = false -- cannot be true if molten_image_provider = "wezterm"
    vim.g.molten_auto_open_output = true -- cannot be true if molten_image_provider = "wezterm"
    vim.g.molten_output_show_more = true
    -- vim.g.molten_image_provider = 'wezterm'
    vim.g.molten_output_virt_lines = true
    vim.g.molten_split_direction = 'right' --direction of the output window, options are "right", "left", "top", "bottom"
    vim.g.molten_split_size = 40 --(0-100) % size of the screen dedicated to the output window
    vim.g.molten_virt_text_output = true
    vim.g.molten_use_border_highlights = true
    vim.g.molten_virt_lines_off_by_1 = true
    vim.g.molten_auto_image_popup = false
    --TODO add lsp support https://github.com/benlubas/.dotfiles/blob/ff6d9ab00b4aba86ba6608027d561fbe1909ee07/nvim/lua/plugins/lsp.lua#L119
    --TODO add image support
    --TODO cleanup keymaps
    --TODO refactor find venv executables to a single place
end

function M.setup_luasnip()
    require('luasnip').config.setup({})
    require('luasnip.loaders.from_vscode').lazy_load()
    require('luasnip.loaders.from_snipmate').lazy_load()
    require('luasnip.loaders.from_lua').lazy_load()
    local config_path = vim.fn.stdpath('config')
    if config_path ~= nil and type(config_path) == 'string' then
        local luasnip_path = vim.fs.joinpath(config_path, 'LuaSnip/')
        require('luasnip.loaders.from_lua').load({
            paths = {
                luasnip_path,
            },
        })
    end
    -- friendly-snippets - enable standardized comments snippets
    require('luasnip').filetype_extend('typescript', { 'tsdoc' })
    require('luasnip').filetype_extend('javascript', { 'jsdoc' })
    require('luasnip').filetype_extend('lua', { 'luadoc' })
    require('luasnip').filetype_extend('python', { 'pydoc' })
    require('luasnip').filetype_extend('rust', { 'rustdoc' })
    require('luasnip').filetype_extend('cs', { 'csharpdoc' })
    require('luasnip').filetype_extend('java', { 'javadoc' })
    require('luasnip').filetype_extend('c', { 'cdoc' })
    require('luasnip').filetype_extend('cpp', { 'cppdoc' })
    require('luasnip').filetype_extend('php', { 'phpdoc' })
    require('luasnip').filetype_extend('kotlin', { 'kdoc' })
    require('luasnip').filetype_extend('ruby', { 'rdoc' })
    require('luasnip').filetype_extend('sh', { 'shelldoc' })

    require('luasnip-lsp-server').setup({})
end

function M.setup_nvim_lspconfig()
    ---Removing lspconfigs version of these autocmds and reenable my own
    -- vim.api.nvim_del_user_command('LspStart')
    -- vim.api.nvim_del_user_command('LspRestart')
    -- vim.api.nvim_del_user_command('LspStop')

    require('myconfig.lsp.lsp').setup_user_commands()

    --Hotfix for the issues I have if the lsconfigs root pattern function
    require('myconfig.overrides').override_lspconfig_root_pattern()
end

function M.setup_venv_selector() require('venv-selector').setup({}) end

function M.setup_csharpls_extended_lsp_nvim()
    require('csharpls_extended').buf_read_cmd_bind()
end

function M.setup_tiny_code_action_nvim() require('tiny-code-action').setup({}) end

function M.setup_mark_code_action()
    require('mark-code-action').setup({

        marks = {
            DisableDiagnostic = {
                client_name = 'lua_ls',
                kind = 'quickfix',
                title = 'Disable diagnostics on this line (undefined-field).',
            },
            CleanImports = {
                client_name = 'omnisharp',
                kind = 'quickfix',
                title = 'Remove unnecessary usings',
            },
        },
        lsp_timeout_ms = 10000,
    })
end

function M.setup_conform_nvim()
    require('conform').setup({
        formatters_by_ft = {
            lua = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            python = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            typescript = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            javascript = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            typescriptreact = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            javascriptreact = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            css = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            yaml = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            json = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            jsonc = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            json5 = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            ansible = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            --use `:set ft=yaml.ansible` to get treesitter highlights for yaml,
            -- ansible lsp, and prettier formatting TODO set up autocmd to detect ansible
            ['yaml.ansible'] = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            markdown = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            xml = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            graphql = require('myconfig.formatter').get_buffer_enabled_formatter_list,
            sh = require('myconfig.formatter').get_buffer_enabled_formatter_list,
        },
        formatters = {
            ruff = {
                -- TODO fix path
                command = 'C:/Users/crweb/AppData/Local/nvim-data/mason/packages/ruff/venv/Scripts/ruff.exe',
                args = {
                    'format',
                    '--force-exclude',
                    '--stdin-filename',
                    '$FILENAME',
                },
            },
            ---@type conform.FormatterConfigOverride
            injected = {
                options = {
                    ignore_errors = true, -- useful for preventing a single bad block from failing the whole file format
                    lang_to_formatters = {
                        lua = { 'stylua' },
                        python = { 'ruff' },
                        typescript = { 'prettierd' },
                        javascript = { 'prettierd' },
                        typescriptreact = { 'prettierd' },
                        javascriptreact = { 'prettierd' },
                        css = { 'prettierd' },
                        yaml = { 'prettierd' },
                        json = { 'prettierd' },
                        jsonc = { 'prettierd' },
                        json5 = { 'prettierd' },
                        xml = { 'prettierxml' },
                        graphql = { 'prettierd' },
                        sh = { 'shfmt' },
                        c = { 'clang-format' },
                    },
                },
            },
            ---@type conform.FormatterConfigOverride
            prettierd = {
                args = function(_, ctx)
                    if
                        ctx.buf ~= nil
                        and vim.api.nvim_buf_is_valid(ctx.buf)
                        and vim.bo[ctx.buf].filetype == 'markdown'
                    then
                        -- the prettierd config doesn't have options for ft_parsers like prettier does
                        -- at the time of writing this
                        -- TODO maybe create a PR to fix this
                        return {
                            '$FILENAME',
                            '--parser=markdown',
                        }
                    end
                    return { '$FILENAME' }
                end,
            },
            prettier = {
                options = {
                    -- Use a specific prettier parser for a filetype
                    -- Otherwise, prettier will try to infer the parser from the file name
                    ft_parsers = {
                        markdown = 'markdown', -- So that ipynb files converted to markdown with jupytext get formatted
                    },
                    ext_parsers = {
                        -- qmd = "markdown",
                    },
                },
            },
            ---@type conform.FormatterConfigOverride
            xmlformat = {
                command = 'xmlformat',
                args = { '--selfclose', '-' },
            },
            ---@type conform.FormatterConfigOverride
            prettierxml = {
                --TODO the default prettier command may have the same issue where it
                --needs a '--'
                --TODO add range version of xml formatting
                command = 'npm',
                args = {
                    '--silent',
                    'run',
                    'format',
                    '--', --npm now requires command args to follow `--`
                    '--parser=xml',
                    '--stdin-filepath',
                    '$FILENAME',
                },
                cwd = function(_, _)
                    local config_env = os.getenv('XDG_CONFIG_HOME')
                    if config_env == nil then
                        error(
                            'cannot find XDG_CONFIG_HOME environment variable'
                        )
                    end
                    local config_path = vim.fn.expand(config_env)

                    return vim.fs.joinpath(config_path, 'cli-tools', 'prettier')
                end,
            },
        },
        -- enable format-on-save
        format_on_save = require('myconfig.formatter').format_on_save,
        format_after_save = require('myconfig.formatter').format_after_save,
    })
    -- -- Set this value to true to silence errors when formatting a block fails
    -- require('conform.formatters.injected').options.ignore_errors = false

    vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"

    vim.keymap.set({ 'n', 'x' }, 'grf', function()
        local params =
            require('myconfig.formatter').construct_conform_formatting_params()
        require('conform').format(params)
    end, {
        desc = 'Conform: Format buffer',
    })
end

function M.setup_overseer_nvim()
    require('overseer').setup({
        output = {
            --Old versions of windows/powershell won't emit all the characters needed
            --to determine if the line feed at the end of the line was from the
            --source program or from line wrapping. When that happens it becomes impossible
            --to parse things like file paths from the terminal output. To fix this we
            --disable fetching the output from the terminal.
            --The trade off is we loose ansi color sequences so all output will display
            --without color.
            --Note: this used to be for the deprecated strategy field
            --but after updating overseer I think this needs to go here now.
            --TODO test if this is still needed.
            use_terminal = not config.use_overseer_strategy_hack,
        },
        -- task_list = {
        --     direction = 'bottom',
        --     min_height = 25,
        --     max_height = 25,
        --     default_detail = 1,
        -- },
        templates = {
            'builtin',
            'hurl.hurl_run',
            'hurl.hurl_run_with_var_file',
            'user.run_script',
        },
        component_aliases = {
            default_neotest = {
                {
                    'on_output_parse',
                    parser = {
                        --TODO  this might not be working anymore after updating overseer
                        diagnostics = {
                            {
                                'extract',
                                '^%s+at%s(.*)%sin%s(.+%.cs):line%s([0-9]+)%s*$',
                                'message',
                                'filename',
                                'lnum',
                            },
                        },
                    },
                },
                'on_result_diagnostics',
                --Im going to try out disabling on_result_diagnostics_quickfix
                --since I can just OverseerQuickAction to add them to the quick fix list
                -- {
                --     'on_result_diagnostics_quickfix',
                --     open = true,
                -- },
                'on_output_summarize',
                'on_exit_set_status',
                'on_complete_notify',
                'on_complete_dispose',
            },
        },
    })

    vim.keymap.set(
        { 'n' },
        '<leader>oo',
        '<cmd>OverseerToggle!<CR>',
        { desc = 'Overseer: Toggle' }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>or',
        '<cmd>OverseerRun<CR>',
        { desc = 'Overseer: Run' }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>oc',
        '<cmd>OverseerRunCmd<CR>',
        { desc = 'Overseer: Run command' }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>oj',
        '<cmd>OverseerLoadBundle<CR>',
        { desc = 'Overseer: Load' }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>od',
        '<cmd>OverseerQuickAction<CR>',
        { desc = 'Overseer: Do quick action' }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>os',
        '<cmd>OverseerTaskAction<CR>',
        { desc = 'Overseer: Select task action' }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>ox',
        '<cmd>OverseerClearCache<CR>',
        { desc = 'Overseer: Clear Cache' }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>og',
        '<cmd>OverseerRestartLast<CR>',
        { desc = 'Overseer: Restart Last' }
    )
    vim.keymap.set(
        { 'n' },
        '<leader>oq',
        '<cmd>OverseerQuickAction open output in quickfix<CR>',
        { desc = 'Overseer: put the diagnostics results into quickfix' }
    )
    -- vim.keymap.set(
    --     { 'n'},
    --     '<leader>ow',
    --     '<cmd>OverseerQuickAction open output in loclist<CR>',
    --     { desc = 'Overseer: put the diagnostics results into loclist' }
    -- )
end

function M.setup_mason_nvim()
    require('mason').setup({})

    --Mark down lsp comparison
    --
    -- Completion
    -- - markdown_oxide - keeps periods in note references and also completes headers (better completion)
    -- - marksman - removes periods by default (can be configured to keep periods) in note references and does not complete headers
    --
    -- Hover
    -- - markdown_oxide - hover always preview the current note (can be disabled in .moxide.toml)
    -- - marksman - hover over note references previews the note
    --
    -- Go To Definition
    -- - markdown_oxide - not supported
    -- - marksman - goes to note reference
    --
    -- Code References
    -- - marksman
    --   - create table of contents
    --   - create note for note reference that does not exist
    --
    -- Diagnostics
    -- - marksman - errors for non existent document links
    --
    -- Rename
    -- - markdown_oxide
    --   header rename - did not update links containing the header
    --
    -- Note: create a .moxide.toml file in note folder to get full
    -- capabilities https://oxide.md/v0/References/v0+Configuration+Reference
    --
    -- Note: create a .marksman.toml file in note folder to get full
    -- capabilities https://github.com/artempyanykh/marksman/blob/main/docs/configuration.md

    local ensure_installed = {
        -- LSPs
        --Go to https://github.com/williamboman/mason-lspconfig.nvim to find translations
        --between the mason name and the lspconfig name
        ['pyright'] = 'pyright', -- LSP for python
        ['ruff'] = 'ruff',
        ['marksman'] = 'marksman', -- Markdown
        ['markdown-oxide'] = 'markdown_oxide', -- Markdown notes
        ['lua-language-server'] = 'lua_ls', -- (lua_ls) LSP for lua files
        ['emmylua_ls'] = 'emmylua_ls', --lua
        ['typescript-language-server'] = 'ts_ls', -- tsserver LSP (keywords: typescript, javascript)
        -- ['tsc'] = 'tsc', --TODO add tsc which will replace typescript-language-server
        ['eslint-lsp'] = 'eslint', -- eslint Linter (implemented as a standalone lsp to improve speed)(keywords: javascript, typescript)
        ['ansible-language-server'] = 'ansiblels',
        -- ['omnisharp'] = 'omnisharp', -- C#
        ['csharp-language-server'] = 'csharp_ls', -- C#
        ['gopls'] = 'gopls', -- go lang
        ['rust-analyzer'] = 'rust_analyzer',
        ['yaml-language-server'] = 'yamlls', -- (yamlls) (keywords: yaml)
        ['json-lsp'] = 'jsonls', --(jsonls) (keywords: json)
        ['taplo'] = 'taplo', -- LSP for toml (for pyproject.toml files)
        ['powershell-editor-services'] = 'powershell_es', -- powershell
        ['lemminx'] = 'lemminx', -- xml
        ['sqls'] = 'sqls', -- sql
        ['apex-language-server'] = 'apex_ls', -- salesforce apex
        ['html-lsp'] = 'html', -- html lsp (vscode-html-language-server)

        -- Formatters
        'stylua', -- Formatter for lua files
        'prettier', -- Formatter typescript (keywords: angular, css, flow, graphql, html, json, jsx, javascript, less, markdown, scss, typescript, vue, yaml
        'prettierd', --Uses a daemon for faster formatting (keywords: angular, css, flow, graphql, html, json, jsx, javascript, less, markdown, scss, typescript, vue, yaml)
        'xmlformatter',
        'jq', --json formatter
        'shfmt',

        -- 'fixjson', -- json fixer, fixes invalid json like trailing commas

        -- Debuggers
        'codelldb',
        'debugpy', -- python debugger
        'netcoredbg',
    }

    ---based on https://github.com/WhoIsSethDaniel/mason-tool-installer.nvim/blob/1255518cb067e038a4755f5cb3e980f79b6ab89c/lua/mason-tool-installer/init.lua#L20
    local mason_registry = require('mason-registry')

    ---Installs the mason package
    ---@param mason_package_name string
    ---@param lspconfig_name? string
    local function install_package(mason_package_name, lspconfig_name)
        local mason_package = mason_registry.get_package(mason_package_name)
        if not mason_package:is_installed() then
            vim.notify(
                string.format('%s: installing', mason_package.name),
                vim.log.levels.INFO,
                { title = 'my-mason-tool-installer' }
            )
            mason_package:once('install:success', function()
                vim.schedule(function()
                    vim.notify(
                        string.format(
                            '%s: successfully installed',
                            mason_package.name
                        ),
                        vim.log.levels.INFO,
                        { title = 'my-mason-tool-installer' }
                    )
                    if lspconfig_name ~= nil then
                        vim.lsp.enable(lspconfig_name)
                    end
                end)
            end)

            mason_package:once('install:failed', function()
                vim.schedule(
                    function()
                        vim.notify(
                            string.format(
                                '%s: failed to install',
                                mason_package.name
                            ),
                            vim.log.levels.ERROR,
                            { title = 'my-mason-tool-installer' }
                        )
                    end
                )
            end)
            mason_package:install({ version = nil })
        elseif lspconfig_name ~= nil then
            vim.lsp.enable(lspconfig_name)
        end
    end

    local function install_packages()
        local Set = require('myconfig.utils.datastructure').Set
        local mason_install_exclusion_package_names =
            Set:new(config.exclude_mason_install)

        for key, value in pairs(ensure_installed) do
            local package_name
            local lspconfig_name = nil
            if type(key) == 'string' then
                package_name = key
                lspconfig_name = value
            else
                package_name = value
            end

            if not mason_install_exclusion_package_names:has(package_name) then
                install_package(package_name, lspconfig_name)
            end
        end
    end
    mason_registry.refresh(install_packages)
end

return M
