local H = require('myconfig.picker.helper')
local M = {}

local default_rg_ignore_globs =
    { '!.git', '!venv', '!.venv', '!node_modules', '!bin/', '!obj/' }

local function get_default_rg_ignore_globs(cwd)
    cwd = cwd or vim.fn.getcwd()

    -- copy array
    local rg_ignore_globs = vim.list_extend({}, default_rg_ignore_globs)

    if string.find(cwd, '.gitworktrees') == nil then
        vim.list_extend(rg_ignore_globs, {
            '!.gitworktrees',
        })
    end
    return rg_ignore_globs
end

--- Pick from files
--- A wrapper around the start picker with my default match and show functions
--- that allow changing the case matching
---@param opts? MyPickBuiltinOpts
---@return MyPickItem?
M.start = function(opts)
    opts = opts or {}

    local default_match = nil
    ---@type nil | fun(buf_id:number, items:MyPickItem[], query:string[])
    local default_show = nil
    local default_name = nil
    local default_mappings = {}
    if opts.source.match == nil then
        ---@type MyCaseMethod
        local case_method = 'smartcase'

        ---@type fun(stritems:string[], inds:integer[], query:string[], opts:table?)
        default_match = function(stritems, inds, query, match_opts)
            match_opts = match_opts or {}
            match_opts.case_method = case_method
            return H.default_match(stritems, inds, query, match_opts)
        end

        ---@type fun(buf_id:number, items:MyPickItem[], query:string[])
        default_show = function(buf_id, items, query)
            return H.my_default_show(buf_id, items, query, {
                show_icons = true,
                case_method = case_method,
                match_type = 'dynamic',
            })
        end

        local init_name = opts.source and opts.source.name or 'Pick'
        local get_name = function()
            return string.format('%s (%s)', init_name, case_method)
        end

        local cm = function()
            --rotate through available options
            if case_method == 'ignorecase' then
                case_method = 'strictcase'
            elseif case_method == 'strictcase' then
                case_method = 'smartcase'
            elseif case_method == 'smartcase' then
                case_method = 'ignorecase'
            else
                case_method = 'smartcase'
            end
            require('mini.pick').set_picker_opts({
                source = { name = get_name() },
            })
            require('mini.pick').set_picker_query(
                require('mini.pick').get_picker_query() or {}
            )
        end
        default_mappings.switch_case_method = { char = '<M-e>', func = cm }
        default_name = get_name()
    else
        --If the specifies a match function we won't add a keymap to change the
        --case_method and we will just use a default show that assumes the match
        --uses the dynamic match method and is smartcase
        ---@type fun(buf_id:number, items:MyPickItem[], query:string[])
        default_show = function(buf_id, items, query)
            return H.my_default_show(buf_id, items, query, {
                show_icons = true,
                case_method = 'smartcase',
                match_type = 'dynamic',
            })
        end
    end

    opts = vim.tbl_deep_extend('force', {
        source = {
            items = {},
            match = default_match,
            show = default_show,
            name = default_name,
        },
        mappings = default_mappings,
    }, opts)
    return require('mini.pick').start(opts)
end

--- Pick from cli
--- A wrapper around the cli picker with my default match and show functions
--- that allow changing the case matching
---@param local_opts MyPickCliLocalOpts
---@param opts? MyPickBuiltinOpts
---@return MyPickItem?
---
M.cli = function(local_opts, opts)
    opts = opts or {}

    local default_match = nil
    ---@type nil | fun(buf_id:number, items:MyPickItem[], query:string[])
    local default_show = nil
    local default_name = nil
    local default_mappings = {}
    if opts.source.match == nil then
        ---@type MyCaseMethod
        local case_method = 'smartcase'

        ---@type fun(stritems:string[], inds:integer[], query:string[], opts:table?)
        default_match = function(stritems, inds, query, match_opts)
            match_opts = match_opts or {}
            match_opts.case_method = case_method
            return H.default_match(stritems, inds, query, match_opts)
        end

        ---@type fun(buf_id:number, items:MyPickItem[], query:string[])
        default_show = function(buf_id, items, query)
            return H.my_default_show(buf_id, items, query, {
                show_icons = true,
                case_method = case_method,
                match_type = 'dynamic',
            })
        end

        local init_name = opts.source and opts.source.name or 'Pick'
        local get_name = function()
            return string.format('%s (%s)', init_name, case_method)
        end

        local cm = function()
            --rotate through available options
            if case_method == 'ignorecase' then
                case_method = 'strictcase'
            elseif case_method == 'strictcase' then
                case_method = 'smartcase'
            elseif case_method == 'smartcase' then
                case_method = 'ignorecase'
            else
                case_method = 'smartcase'
            end
            require('mini.pick').set_picker_opts({
                source = { name = get_name() },
            })
            require('mini.pick').set_picker_query(
                require('mini.pick').get_picker_query() or {}
            )
        end
        default_mappings.switch_case_method = { char = '<M-e>', func = cm }
        default_name = get_name()
    else
        --If the specifies a match function we won't add a keymap to change the
        --case_method and we will just use a default show that assumes the match
        --uses the dynamic match method and is smartcase
        ---@type fun(buf_id:number, items:MyPickItem[], query:string[])
        default_show = function(buf_id, items, query)
            return H.my_default_show(buf_id, items, query, {
                show_icons = true,
                case_method = 'smartcase',
                match_type = 'dynamic',
            })
        end
    end

    opts = vim.tbl_deep_extend('force', {
        source = {
            items = {},
            match = default_match,
            show = default_show,
            name = default_name,
        },
        mappings = default_mappings,
    }, opts)

    return require('mini.pick').builtin.cli(local_opts, opts)
end

--- Pick from files
--- Modified from https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L1331
---
--- Lists all files recursively in all subdirectories. Tries to use one of the
--- CLI tools to create items (see |require('mini.pick')-cli-tools|): `rg`, `fd`, `git`.
--- If none is present, uses fallback which utilizes |vim.fs.dir()|.
---
--- To customize CLI tool search, either use tool's global configuration approach
--- or directly |require('mini.pick').builtin.cli()| with specific command.
---
---@param local_opts? MyFindFilesLocalOpts
---   Possible fields:
---   - <tool> `(string)` - which tool to use. One of "rg", "fd", "git", "fallback".
---     Default: whichever tool is present, trying in that same order.
---@param opts? MyPickBuiltinOpts
M.files_with_glob = function(local_opts, opts)
    opts = opts or {}

    ---@type MyFindFilesLocalOpts
    local_opts = vim.tbl_deep_extend('force', { tool = nil }, local_opts or {})
    local tool = local_opts.tool or H.files_get_tool()

    if tool == 'fallback' then
        local cwd = H.full_path(opts.source.cwd or vim.fn.getcwd())
        opts.source.items = function() H.files_fallback_items(cwd) end
        return M.start(opts)
    end

    ---@type MyPickBuiltinOpts
    local default_opts = {
        source = {
            name = string.format('Files (%s)', tool),
        },
    }

    opts = vim.tbl_deep_extend('force', default_opts, opts)

    local rg_tool_opts = local_opts.rg_tool_opts or {}

    ---@type string[]
    local globs = {}
    local unevaluated_globs = rg_tool_opts.globs or {}
    if type(unevaluated_globs) == 'function' then
        globs = unevaluated_globs(local_opts, opts)
    elseif
        type(unevaluated_globs) == 'table'
        and H.is_array_of(unevaluated_globs, 'string')
    then
        globs = unevaluated_globs
    end

    ---@type EvaluatedRgToolOpts
    local evaluated_rg_tool_opts = {
        globs = globs,
        show_hidden = vim.nonnil(rg_tool_opts.show_hidden, false) or false,
        ignore_vcs = vim.nonnil(rg_tool_opts.ignore_vcs, false) or false,
    }

    return M.cli({
        command = H.files_get_command(tool, evaluated_rg_tool_opts),
        postprocess = function(items)
            if opts.source.default_items ~= nil then
                vim.list_extend(items, opts.source.default_items)
            end
            return items
        end,
    }, opts)
end

--- Pick from pattern matches with live feedback
--- Modified from https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L1413
---
---
--- Perform pattern matching treating prompt as pattern. Gives live feedback on
--- which matches are found. Use |require('mini.pick')-actions-refine| to revert to regular
--- matching. Use <C-o> to restrict search to files matching glob patterns.
--- Use <C-e> to change pattern matching method. Tries to use one of the CLI
--- tools to create items (see |require('mini.pick')-cli-tools|): `rg`, `git`. If none is
--- present, error is thrown (for performance reasons).
---
---@param local_opts MyGrepLiveLocalOpts
---   Possible fields:
---   - <tool> `(string)` - which tool to use. One of "rg", "git".
---     Default: whichever tool is present, trying in that same order.
---   - __pick_builtin_grep_globs
---     Use <C-o> custom mapping to add glob to the array. It uses |MiniInput.get()|
---     (if enabled) to show input in |'winbar'| or |'statusline'| (depending of
---     whether content is from bottom).
---   - __pick_builtin_grep_method
---     Use <C-e> custom mapping to add glob to the array.
---@param opts? MyPickBuiltinOpts
M.grep_live = function(local_opts, opts)
    local_opts = local_opts or {}

    local tool = local_opts.tool or H.grep_get_tool()
    if tool == nil then
        error('`grep_live` needs non-fallback executable tool.', 0)
    end
    vim.validate(
        'tool',
        tool,
        function(v) return vim.list_contains({ 'rg', 'git' }, v) end,
        "'rg', 'git'"
    )
    if vim.fn.executable(tool) ~= 1 then
        error('`grep_live` needs an executable tool.', 0)
    end

    local globs = local_opts.globs or {}
    vim.validate(
        'globs',
        globs,
        function(v) return H.is_array_of(v, 'string') end,
        'must be list of strings'
    )

    local globs_suffix = #globs == 0 and ''
        or (' | ' .. table.concat(globs, ', '))

    ---@type MyGrepMethod
    local method = local_opts.method or 'regex'
    vim.validate(
        'method',
        method,
        function(v) return vim.list_contains({ 'regex', 'plain' }, v) end,
        "'regex', 'plain'"
    )

    ---@type MyCaseMethod
    local case_method = local_opts.case_method or 'smartcase'
    vim.validate(
        'case_method',
        case_method,
        function(v)
            return vim.list_contains(
                { 'smartcase', 'ignorecase', 'strictcase' },
                v
            )
        end,
        "'smartcase', 'ignorecase', 'strictcase'"
    )

    opts = opts or {}
    local init_name = opts.source and opts.source.name or 'Grep live'
    local get_name = function()
        return string.format(
            '%s (%s %s %s %s)',
            init_name,
            tool,
            method,
            case_method,
            globs_suffix
        )
    end

    local cwd = H.full_path(opts.source and opts.source.cwd or vim.fn.getcwd())
    local set_items_opts, spawn_opts =
        { do_match = false, querytick = require('mini.pick').get_querytick() },
        { cwd = cwd }
    local sys = { kill = function() end }
    local match = function(_, _, query)
        sys:kill()
        if require('mini.pick').get_querytick() == set_items_opts.querytick then
            return
        end
        if #query == 0 then
            sys = { kill = function() end }
            return require('mini.pick').set_picker_items({}, set_items_opts)
        end

        set_items_opts.querytick = require('mini.pick').get_querytick()
        local command = H.grep_get_command(
            tool,
            table.concat(query),
            globs,
            method,
            case_method
        )
        sys = require('mini.pick').set_picker_items_from_cli(
            command,
            { set_items_opts = set_items_opts, spawn_opts = spawn_opts }
        ) or { kill = function() end }
    end

    local show = function(buf_id, items, query)
        local match_type = 'exact'

        if method == 'regex' then match_type = 'regex' end

        return H.my_default_show(buf_id, items, query, {
            show_icons = true,
            case_method = case_method,
            match_type = match_type,
        })
    end

    local ag = function()
        table.insert(globs, H.user_input('Glob pattern', nil, 'file', 'window'))
        globs_suffix = #globs == 0 and ''
            or (' | ' .. table.concat(globs, ', '))
        require('mini.pick').set_picker_opts({ source = { name = get_name() } })
        require('mini.pick').set_picker_query(
            require('mini.pick').get_picker_query() or {}
        )
    end
    local sm = function()
        method = method == 'regex' and 'plain' or 'regex'
        require('mini.pick').set_picker_opts({ source = { name = get_name() } })
        require('mini.pick').set_picker_query(
            require('mini.pick').get_picker_query() or {}
        )
    end

    local cm = function()
        --rotate through available options
        if case_method == 'ignorecase' then
            case_method = 'strictcase'
        elseif case_method == 'strictcase' then
            case_method = 'smartcase'
        elseif case_method == 'smartcase' then
            case_method = 'ignorecase'
        else
            case_method = 'smartcase'
        end
        require('mini.pick').set_picker_opts({ source = { name = get_name() } })
        require('mini.pick').set_picker_query(
            require('mini.pick').get_picker_query() or {}
        )
    end

    local mappings = {
        add_glob = { char = '<C-o>', func = ag },
        switch_method = { char = '<C-e>', func = sm },
        switch_case_method = { char = '<M-e>', func = cm },
    }

    opts = vim.tbl_deep_extend('force', opts, {
        source = {
            items = {},
            match = match,
            show = show,
            name = get_name(),
        },
        mappings = mappings,
    })
    return M.start(opts)
end

-------------------------------------------------------------------------------
--- Pick files
function M.files_picker()
    return M.files_with_glob(
        {
            rg_tool_opts = {
                globs = get_default_rg_ignore_globs(),
                show_hidden = true,
            },
        }, -- tool options
        {
            source = {
                name = 'Find Files',
            },
        }
    )
end

-------------------------------------------------------------------------------
--- Pick harpoon items

function M.harpoon_picker()
    local harpoon = require('myconfig.harpoon')
    local file_paths = {}
    for _, item in ipairs(harpoon:list().items) do
        -- Decode dynamic harpoon items based on current date
        local list_item_value, _ = string.gsub(
            item.value,
            '^%${(.*)}$',
            function(n) return os.date(n) end
        )
        table.insert(file_paths, list_item_value)
    end

    return M.start({
        source = {
            name = 'Harpoon',
            items = file_paths,
        },
    })
end

-------------------------------------------------------------------------------
--- Pick project folders
function M.projects_picker()
    -- Fetch the project paths array using your existing utility function
    local project_paths = require('myconfig.utils.path').get_project_paths()

    return M.start({
        source = {
            name = 'My Projects',
            items = project_paths,
        },

        -- mappings = {
        --     --TODO add a mapping to switch to a find files for the project at the cursor
        --     find_files = { char = '<C-tbd>', func = tbd },
        --     --TODO add a mapping to switch to live grep on the project at the cursor
        --     live_grep = { char = '<C-tbd>', func = tbd },
        -- },
    })
end

-------------------------------------------------------------------------------
--- Pick pocs folders
function M.pocs_picker()
    return M.start({
        source = {
            name = 'My Projects',
            items = require('myconfig.utils.path').get_poc_paths(),
        },
        -- mappings = {
        --     --TODO add a mapping to switch to a find files for the poc at the cursor
        --     find_files = { char = '<C-tbd>', func = tbd },
        --     --TODO add a mapping to switch to live grep on the poc at the cursor
        --     live_grep = { char = '<C-tbd>', func = tbd },
        -- },
    })
end

-------------------------------------------------------------------------------
--- Pick notes

function M.notes_files_picker()
    local cwd = require('myconfig.utils.path').get_my_notes_dir()
    return M.files_with_glob(
        {
            rg_tool_opts = {
                globs = get_default_rg_ignore_globs(cwd),
            },
        }, -- tool options
        {
            source = {
                name = 'Find Files (Notes)',
                -- Overrides the current working directory to just your notes directory
                cwd = cwd,
            },
        }
    )
end

function M.notes_grep_picker()
    local cwd = require('myconfig.utils.path').get_my_notes_dir()
    M.grep_live(
        {
            globs = get_default_rg_ignore_globs(cwd),
        }, -- tool options
        {
            source = {
                name = 'Live Grep (Notes)',
                -- Scopes the live grep search to your notes directory
                cwd = cwd,
            },
        }
    )
end

-------------------------------------------------------------------------------
--- Pick my dotfiles config

function M.neovim_config_find_files_picker()
    local cwd = require('myconfig.utils.path').get_nvim_config_dir()
    return M.files_with_glob({
        rg_tool_opts = {
            globs = get_default_rg_ignore_globs(cwd),
            show_hidden = true,
        },
    }, {
        source = {
            name = 'Find Files (neovim config)',
            cwd = cwd,
        },
    })
end

function M.neovim_config_grep_files_picker()
    local cwd = require('myconfig.utils.path').get_nvim_config_dir()
    M.grep_live({
        globs = get_default_rg_ignore_globs(cwd),
    }, {
        source = {
            name = 'Live Grep (neovim config)',
            cwd = cwd,
        },
    })
end

-------------------------------------------------------------------------------
--- Pick my skeletons

function M.skeleton_find_files_picker()
    local cwd = require('myconfig.utils.path').get_skeleton_dir()
    return M.files_with_glob({
        rg_tool_opts = {
            globs = get_default_rg_ignore_globs(cwd),
            show_hidden = true,
        },
    }, {
        source = {
            name = 'Find Files (skeletons)',
            cwd = cwd,
        },
    })
end

function M.skeleton_grep_files_picker()
    local cwd = require('myconfig.utils.path').get_skeleton_dir()
    M.grep_live({
        globs = get_default_rg_ignore_globs(cwd),
    }, {
        source = {
            name = 'Live Grep (skeletons)',
            cwd = cwd,
        },
    })
end

-------------------------------------------------------------------------------
--- Pick neovim data folder

function M.neovim_data_find_files()
    local cwd = require('myconfig.utils.path').get_nvim_data_dir()
    return M.files_with_glob({
        rg_tool_opts = {
            globs = get_default_rg_ignore_globs(cwd),
            show_hidden = true,
        },
    }, {
        source = {
            name = 'Find Files (neovim data)',
            cwd = cwd,
        },
    })
end

function M.neovim_data_live_grep()
    local cwd = require('myconfig.utils.path').get_nvim_data_dir()
    M.grep_live({
        globs = get_default_rg_ignore_globs(cwd),
    }, {
        source = {
            name = 'Live Grep (neovim data)',
            cwd = cwd,
        },
    })
end

-------------------------------------------------------------------------------
--- Pick neovim plugins

function M.neovim_plugin_find_files()
    local cwd = require('myconfig.utils.path').get_nvim_plugins_dir()
    return M.files_with_glob({
        rg_tool_opts = {
            globs = get_default_rg_ignore_globs(cwd),
            show_hidden = true,
        },
    }, {
        source = {
            name = 'Find Files (neovim plugin)',
            cwd = cwd,
        },
    })
end

function M.neovim_plugin_find_dir()
    return M.start({
        source = {
            name = 'Plugin Directories',
            items = require('myconfig.utils.path').list_nvim_plugin_dirs(),
        },
        -- mappings = {
        --     --TODO add a mapping to switch to a find files for the poc at the cursor
        --     find_files = { char = '<C-tbd>', func = tbd },
        --     --TODO add a mapping to switch to live grep on the poc at the cursor
        --     live_grep = { char = '<C-tbd>', func = tbd },
        -- },
    })
end
function M.neovim_plugin_live_grep()
    local cwd = require('myconfig.utils.path').get_nvim_plugins_dir()
    M.grep_live({
        globs = get_default_rg_ignore_globs(cwd),
    }, {
        source = {
            name = 'Live Grep (neovim plugin)',
            cwd = cwd,
        },
    })
end

-------------------------------------------------------------------------------
--- Pick neovim runtime files

function M.neovim_runtime_find_files()
    local cwd = require('myconfig.utils.path').get_vimruntime_dir()
    return M.files_with_glob({
        rg_tool_opts = {
            globs = get_default_rg_ignore_globs(cwd),
            show_hidden = true,
        },
    }, {
        source = {
            name = 'Find Files (neovim runtime)',
            cwd = cwd,
        },
    })
end

function M.neovim_runtime_live_grep()
    local cwd = require('myconfig.utils.path').get_vimruntime_dir()
    M.grep_live({
        globs = get_default_rg_ignore_globs(cwd),
    }, {
        source = {
            name = 'Live Grep (neovim runtime)',
            cwd = cwd,
        },
    })
end

-------------------------------------------------------------------------------
---Yaml schema picker
---This is based on https://github.com/someone-stole-my-name/yaml-companion.nvim/blob/131b0d67bd2e0f1a02e0daf2f3460482221ce3c0/lua/telescope/_extensions/yaml_schema_builtin.lua
---which got archived and then converted to mini.pick

--- gets or sets the schema in its context and lsp
---@param bufnr number
---@param new_schema MyYamlSchema | nil
local function set_schema(bufnr, new_schema)
    --Note: for this to work you also need to run the `yaml/supportSchemaSelection`
    --lsp notification to tell yamlls that we may select a schema. I do this in my
    --lsp attach autocmd.
    if bufnr == 0 then bufnr = vim.api.nvim_get_current_buf() end

    if new_schema and new_schema.uri and new_schema.name then
        vim.b[bufnr].yaml_schema = new_schema

        local bufuri = vim.uri_from_bufnr(bufnr)

        local clients = vim.lsp.get_clients({
            bufnr = bufnr,
            name = 'yamlls',
        })
        if #clients < 1 then return end
        local client = clients[1]
        local settings = client.settings

        -- we don't want more than 1 schema per file
        -- Note: this is wierd and I think it may have issues
        -- when using more than one yaml file
        ---@diagnostic disable-next-line: undefined-field
        for key, _ in pairs(settings.yaml.schemas) do
            ---@diagnostic disable-next-line: undefined-field
            if settings.yaml.schemas[key] == bufuri then
                ---@diagnostic disable-next-line: undefined-field
                settings.yaml.schemas[key] = nil
            end
        end

        local override = {}
        override[new_schema.uri] = bufuri

        vim.notify(
            string.format(
                'file=%s schema=%s set new override',
                bufuri,
                new_schema.uri
            ),
            vim.log.levels.INFO
        )

        settings = vim.tbl_deep_extend(
            'force',
            settings,
            { yaml = { schemas = override } }
        )
        client.settings = vim.tbl_deep_extend(
            'force',
            settings,
            { yaml = { schemas = override } }
        )

        client:notify(
            vim.lsp.protocol.Methods.workspace_didChangeConfiguration,
            {
                settings = client.settings,
            }
        )
    end
end

---@return MyYamlSchema[]
local function get_schemas()
    local r = {}
    --schemastore strangely usees the .json.schemas() function to return the master
    --list of schemas which includes the schema name. Strangely .yaml.schemas()
    --does not have the schema name
    for _, schema in ipairs(require('schemastore').json.schemas()) do
        table.insert(r, {
            name = schema.name,
            uri = schema.url,
            -- The label used for the item
            text = string.format('%s: %s', schema.name, schema.url),
        })
    end
    return r
end
function M.yaml_schema()
    local bufnr = vim.api.nvim_get_current_buf()
    return M.start({
        source = {
            name = 'Schema',
            items = get_schemas(),
            -- Replaces Telescope's attach_mappings selection behavior
            choose = function(entry)
                local schema = {
                    name = entry.name,
                    uri = entry.uri,
                }
                set_schema(bufnr, schema)
            end,
        },
    })
end

-------------------------------------------------------------------------------
---luasnip picker for picking snippets
--- Logic based on https://github.com/benfowler/telescope-luasnip.nvim/blob/07a2a2936a7557404c782dba021ac0a03165b343/lua/telescope/_extensions/luasnip.lua
--- where I converted the Telescope to a mini.pick picker

local filter_description = function(name, description)
    local result = ''
    if description and #description > 1 then
        for _, line in ipairs(description) do
            result = result .. line .. ' '
        end
    elseif name and description and description[1] ~= name then
        result = description[1]
    end

    return result
end
local filter_null = function(str, default)
    return str and str or (default and default or '')
end
local default_search_text = function(entry)
    local context = entry.context
    return filter_null(context.trigger)
        .. ' '
        .. filter_null(context.name)
        .. ' '
        .. entry.ft
        .. ' '
        .. filter_description(context.name, context.description)
end

local get_docstring = function(ft, context)
    local docstring = {}
    if context then
        ---@type LuaSnip.Snippet[] this function returns a list if ft is not nil
        local snips_for_ft = require('luasnip').get_snippets(ft)

        if snips_for_ft then
            for _, snippet in pairs(snips_for_ft) do
                if
                    ---@diagnostic disable-next-line: undefined-field
                    context.name == snippet.name
                    and context.trigger == snippet.trigger
                then
                    local raw_docstring = snippet:get_docstring()
                    if type(raw_docstring) == 'string' then
                        for chunk in
                            ---@diagnostic disable-next-line: param-type-mismatch
                            string.gmatch(snippet:get_docstring(), '[^\n]+')
                        do
                            docstring[#docstring + 1] = chunk
                        end
                    else
                        docstring = raw_docstring
                    end
                end
            end
        end
    end
    return docstring
end

function M.luasnip_picker()
    local opts = {
        preview = {
            check_mime_type = true,
        },
    }
    local items = {}

    local available = require('luasnip').available()
    for filename, file in pairs(available) do
        for _, snippet in ipairs(file) do
            if snippet ~= nil then
                local ft = filename == '' and '-' or filename
                local item = {
                    ft = ft,
                    context = snippet,
                    -- The item label
                    text = string.format(
                        '%-12s │ %-24s │ %-16s │ %s',
                        ft,
                        snippet.name,
                        snippet.trigger,
                        filter_description(snippet.name, snippet.description)
                    ),
                }
                table.insert(items, item)
            end
        end
    end

    table.sort(items, function(a, b)
        if a.ft ~= b.ft then
            return a.ft > b.ft
        elseif a.context.name ~= b.context.name then
            return a.context.name > b.context.name
        else
            return a.context.trigger > b.context.trigger
        end
    end)

    return M.start({
        source = {
            name = 'LuaSnip',
            items = items,
            -- Mimics default_search_text for filtering matches
            -- TODO play around with match functions
            match = function(items_to_match, _, query)
                local prompt_pattern = vim.pesc(table.concat(query))
                local matches_indexes = {}
                for i, _ in ipairs(items_to_match) do
                    local item = items[i]
                    local text_to_search = default_search_text(item)
                    if
                        string.find(
                            string.lower(text_to_search),
                            string.lower(prompt_pattern),
                            1,
                            true
                        )
                    then
                        table.insert(matches_indexes, i)
                    end
                end
                return matches_indexes
            end,
            -- Custom dynamic previewer callback
            preview = function(bufnr, item)
                local snippet_lines = get_docstring(item.ft, item.context)
                if opts.preview.check_mime_type then
                    vim.bo[bufnr].filetype = item.ft
                end
                vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, snippet_lines)
            end,
            -- Expansion action on confirmation
            choose = function(item)
                vim.schedule(function()
                    local snippetsToExpand = {}
                    require('luasnip').available(function(snippet)
                        if snippet.trigger == item.context.trigger then
                            table.insert(snippetsToExpand, snippet)
                        end
                        return nil
                    end)

                    if #snippetsToExpand > 0 then
                        vim.cmd(':startinsert!')
                        vim.defer_fn(
                            function()
                                require('luasnip').snip_expand(
                                    snippetsToExpand[1]
                                )
                            end,
                            50
                        )
                    else
                        error(
                            "mini.pick luasnip: snippet '"
                                .. item.context.name
                                .. "' was selected, but there are no snippets to expand!"
                        )
                    end
                end)
            end,
        },
    })
end

-------------------------------------------------------------------------------
---Media files picker
---Based on https://github.com/nvim-telescope/telescope-media-files.nvim
---converted to mini.pick

---Get file extension from path
---@param url string file path or url
---@return string
local function get_file_extension(url)
    local extension_match = url:match('^.+(%..+)$')
    if type(extension_match) == 'string' then
        local extension, _ = string.gsub(extension_match, '%.', '')
        return extension
    else
        return ''
    end
end

---@class PreviewDrawerOptions
---@field path string
---@field preview_width number
---@field preview_height number

---Creates the image preview command
---@param opts PreviewDrawerOptions
---@return string[] | nil command and arguments or nil if error
---@return string? error
local function image_preview(opts)
    local chafa_cmd_name = 'chafa'
    if vim.fn.executable(chafa_cmd_name) == 0 then
        return nil,
            'Warning: Image preview requires chafa. Install it first to view preview.'
    end
    return {
        chafa_cmd_name,
        vim.fs.abspath(vim.fs.normalize(opts.path)),
        '--format=symbols',
        '--clear',
        '--size',
        string.format('%sx%s', opts.preview_width, opts.preview_height),
    },
        nil
end

---@param opts PreviewDrawerOptions
---@return string[] | nil command and arguments or nil if error
---@return string? error
local function gif_preview(opts)
    local chafa_cmd_name = 'chafa'
    if vim.fn.executable(chafa_cmd_name) == 0 then
        return nil,
            'Warning: Image preview requires chafa. Install it first to view preview.'
    end
    return {
        chafa_cmd_name,
        vim.fs.abspath(vim.fs.normalize(opts.path)),
        '--format=symbols',
        '--clear',
        '--size',
        string.format('%sx%s', opts.preview_width, opts.preview_height),
    },
        nil
end

---@param _opts PreviewDrawerOptions
---@return string[] | nil command and arguments or nil if error
---@return string? error
---@diagnostic disable-next-line: unused-local
local function video_preview(_opts)
    -- TODO
    return nil, 'unimplemented video preview'
    -- if ! command -v viu &> /dev/null; then
    --   echo "ffmpegthumbnailer could not be found in your path,\nplease install it to display video previews"
    --   exit
    -- fi
    -- path="${2##*/}"
    -- echo -e "Loading preview..\nFile: $path"
    -- ffmpegthumbnailer -i "$2" -o "${TMP_FOLDER}/${path}.png" -s 0 -q 10
    -- clear
    -- render_at_size "${5}" "${6}" "${TMP_FOLDER}/${path}.png" "${7}"

    -- return get_render_at_size_command(opts.path, opts.preview_width, opts.preview_height)
end

---@param _opts PreviewDrawerOptions
---@return string[] | nil command and arguments or nil if error
---@return string? error
---@diagnostic disable-next-line: unused-local
local function pdf_preview(_opts)
    return nil, 'unimplemented pdf preview'
    -- path="${2##*/}"
    --   echo -e "Loading preview..\nFile: $path"
    --   [[ ! -f "${TMP_FOLDER}/${path}.png" ]] && pdftoppm -png -singlefile "$2" "${TMP_FOLDER}/${path}.png"
    --   clear
    --   render_at_size "${5}" "${6}" "${TMP_FOLDER}/${path}.png" "${7}"

    -- return get_render_at_size_command(opts.path, opts.preview_width, opts.preview_height)
end

local draw_matcher = {
    ['jpg'] = image_preview,
    ['png'] = image_preview,
    ['jpeg'] = image_preview,
    ['webp'] = image_preview,
    ['svg'] = image_preview,
    ['gif'] = gif_preview,
    ['avi'] = video_preview,
    ['mp4'] = video_preview,
    ['wmv'] = video_preview,
    ['dat'] = video_preview,
    ['3gp'] = video_preview,
    ['ogv'] = video_preview,
    ['mkv'] = video_preview,
    ['mpg'] = video_preview,
    ['mpeg'] = video_preview,
    ['vob'] = video_preview,
    ['m2v'] = video_preview,
    ['mov'] = video_preview,
    ['webm'] = video_preview,
    ['mts'] = video_preview,
    ['m4v'] = video_preview,
    ['rm'] = video_preview,
    ['qt'] = video_preview,
    ['divx'] = video_preview,
    ['pdf'] = pdf_preview,
    ['epub'] = pdf_preview,
}
local function get_media_preview_command(preview_winid, media_file_path)
    local preview_width = vim.api.nvim_win_get_width(preview_winid)
    local preview_height = vim.api.nvim_win_get_height(preview_winid)

    local extension = get_file_extension(media_file_path)

    local preview_drawer = draw_matcher[extension]
    if preview_drawer then
        return preview_drawer({
            path = media_file_path,
            preview_width = preview_width,
            preview_height = preview_height,
        })
    else
        return nil, 'Invalid file type'
    end
end
function M.media_files()
    -- Ensure filetypes table exists or falls back to standard image extensions
    local filetypes = { 'png', 'jpg', 'gif', 'mp4', 'webm', 'pdf' }

    local glob_pattern = string.format('*.{%s}', table.concat(filetypes, ','))

    local command =
        { 'rg', '--files', '--color=never', '--glob', glob_pattern, '.' }

    M.cli({ command = command }, {
        source = {
            name = 'Media Files',
            -- Replaces the attach_mappings behavior
            choose = function(item)
                if item and item ~= '' then
                    -- Resolve full path name if needed, then copy to target register
                    local filename = vim.fn.fnamemodify(item, ':p')
                    vim.fn.setreg(vim.v.register, filename)
                    vim.notify(
                        string.format(
                            'The image path has been copied! %s',
                            filename
                        ),
                        vim.log.levels.INFO
                    )
                end
            end,
            preview = function(bufnr, item)
                local preview_winid =
                    require('mini.pick').get_picker_state().windows.main
                --Format file as an absolute path with respect to pickers cwd
                local media_file_path = vim.fn.fnamemodify(item, ':p')

                local cmd, err =
                    get_media_preview_command(preview_winid, media_file_path)
                if cmd then
                    vim.api.nvim_buf_call(
                        bufnr,
                        function()
                            vim.fn.jobstart(cmd, {
                                cwd = vim.fn.getcwd(),
                                term = true,
                            })
                        end
                    )
                elseif err ~= nil then
                    vim.api.nvim_buf_set_lines(bufnr, 0, 0, false, { err })
                end
            end,
        },
    })
end

-------------------------------------------------------------------------------
---dap pickers

function M.process_picker()
    local processes = require('dap.utils').get_processes()
    local items = {}
    for _, process in ipairs(processes) do
        table.insert(items, {
            pic = process.pid,
            name = process.name,
            --The label for each item
            text = string.format('id=%d name=%s', process.pid, process.name),
        })
    end
    local item = M.start({
        source = {
            name = 'Pick Process',
            items = items,
            choose = function(_) end,
        },
    })
    return item
end

function M.executable_picker()
    require('myconfig.dap').shellslash_hack()
    local command = {
        'rg',
        '--files',
        '--hidden',
        '--ignore-vcs', -- So that ripgrep won't ignore gitignore files

        '--glob',
        '!node_modules',
        '--glob',
        '!venv',
        '--glob',
        '!.venv',

        --We only want .exe and .dll files
        '--glob',
        '*.exe',
        '--glob',
        '*.dll',
    }

    return M.cli({ command = command }, {
        source = {
            name = 'Path to executable/dll',
            -- Replaces the attach_mappings behavior
            choose = function(_) end,
        },
    })
end

-------------------------------------------------------------------------------
---hurl pickers

---@param opts? MyPickBuiltinOpts
function M.hurl_files_picker(opts)
    opts = vim.tbl_deep_extend(
        'force',
        { source = { name = 'Find Files (Hurl files)' } },
        opts or {}
    )
    local globs = get_default_rg_ignore_globs()
    table.insert(globs, '*.hurl')
    return M.files_with_glob({
        rg_tool_opts = {
            globs = globs,
            show_hidden = true,
            ignore_vcs = true,
        },
    }, opts)
end

---@param opts? MyPickBuiltinOpts
function M.env_files_picker(opts)
    opts = vim.tbl_deep_extend(
        'force',
        { source = { name = 'Find Files (env files)' } },
        opts or {}
    )
    local globs = get_default_rg_ignore_globs()
    table.insert(globs, '*.env')
    return M.files_with_glob({
        rg_tool_opts = {
            globs = globs,
            show_hidden = true,
            ignore_vcs = true,
        },
    }, opts)
end

return M
