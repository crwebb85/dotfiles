local H = {}

---@class EvaluatedRgToolOpts
---@field globs string[]
---@field show_hidden boolean will show hidden files
---@field ignore_vcs boolean won't use gitignore for determining file globs

---@class RgToolOpts
---@field globs? string[]|fun(local_opts, opts?: MyPickBuiltinOpts):string[]
---@field show_hidden? boolean (default: false) will show hidden files
---@field ignore_vcs? boolean (default: false) won't use gitignore for determining file globs

---@class MyFindFilesLocalOpts
---@field tool? MyFindToolEnum
---@field rg_tool_opts? RgToolOpts -- used to build rg command. Only used if tool is rg.

---@class MyGrepLiveLocalOpts
---@field tool? MyGrepToolEnum
---@field globs? string[]
---@field method? MyGrepMethod
---@field case_method? MyCaseMethod

---@class MyPickCliLocalOpts
---@field command? string[]
---@field postprocess? fun(items:MyPickItemString[]):MyPickItemString[]
---@field spawn_opts? table

---@class MyPickDefaultMatchOpts
---@field case_method? MyCaseMethod Default: smartcase
---@field sync? boolean Whether to match synchronously. Default: `false`.
---@field preserve_order? boolean Whether to skip sort step. Default: `false`.

---@class MyShowOpt
---@field show_icons? boolean
---@field icons? table
---@field case_method? MyCaseMethod
---@field match_type? MyPickMatchType default 'dynamic'

---@alias MyPickResolvedItem MyPickItemTable | MyPickItemString

---@alias MyPickItem  MyPickResolvedItem | MyPickItemFunction

---@alias MyPickItemTable table

---@alias MyPickItemFunction fun(): MyPickResolvedItem

---@alias MyPickItemString string

---@class MyPickBaseItem
---@field lnum? integer
---@field end_lnum? integer
---@field col? integer
---@field end_col? integer
---@field text? string

---@class MyPickBufferItem : MyPickBaseItem
---@field type 'buffer'
---@field buf_id integer
---@field path? string

---@class MyPickFilePathItem  : MyPickBaseItem
---@field type 'file' | 'uri'
---@field path string

---@class MyPickDirectoryPathItem
---@field type 'directory'
---@field path string

---@class MyPickEmptyItem

---MyPickBuiltinOpts is supposed to be equivalent to __pick_builtin_opts
---but without being nullable
---@alias MyPickBuiltinOpts  table

---@alias MyGrepMethod 'regex' | 'plain'

---@alias MyCaseMethod 'smartcase' | 'ignorecase' |  'strictcase'

---@alias MyFindToolEnum "rg"|'fd'|'git'|'fallback'

---@alias MyGrepToolEnum "rg"|'git'

---@alias MyPickFsType 'none' | 'file' | 'directory' | 'uri'

---@alias MyPickMatchType 'useall' | 'fuzzy' | 'exact' | 'regex' | 'dynamic'

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L1946
H.ns_id = {
    matches = vim.api.nvim_create_namespace('MiniPickMatches'),
    headers = vim.api.nvim_create_namespace('MiniPickHeaders'),
    preview = vim.api.nvim_create_namespace('MiniPickPreview'),
    ranges = vim.api.nvim_create_namespace('MiniPickRanges'),
    input = vim.api.nvim_create_namespace('MiniPickInput'),
}
---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L1970
H.is_windows = vim.uv.os_uname().sysname == 'Windows_NT'

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L2087
H.create_user_commands = function()
    vim.api.nvim_create_user_command('Pick', function(input)
        local name, local_opts = H.command_parse_fargs(input.fargs)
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
            H.command_complete
        ),
        desc = "Pick from 'mini.pick' registry",
    })
end

-- Command --------------------------------------------------------------------

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L2115
---@param fargs string[]
---@return string
---@return unknown?
function H.command_parse_fargs(fargs)
    local name = fargs[1]
    local opts_parts =
        vim.tbl_map(H.expandcmd, vim.list_slice(fargs, 2, #fargs))
    local tbl_string = string.format('{ %s }', table.concat(opts_parts, ', '))
    local lua_load = loadstring('return ' .. tbl_string)
    if lua_load == nil then
        vim.notify(
            'Could not convert extra command arguments to table: ' .. tbl_string,
            vim.log.levels.ERROR
        )
        return name, nil
    end
    return name, lua_load()
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L2115

---Gets the list of pickers for the user command's complete menu
---@param _ string
---@param CmdLine string
---@param CursorPos number
---@return string[] | nil
H.command_complete = function(_, CmdLine, CursorPos)
    local prefix_from, prefix_to, _ = string.find(CmdLine, '^%S+%s+(%S*)')
    if CursorPos < prefix_from or prefix_to < CursorPos then return {} end
    local candidates = vim.tbl_keys(require('mini.pick').registry)
    table.sort(candidates)
    return candidates
end

-- Picker object --------------------------------------------------------------

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3789
---@param item MyPickItem
---@return string
H.item_to_string = function(item)
    if vim.is_callable(item) then item = item() end
    if type(item) == 'string' then return item end
    if type(item) == 'table' and type(item.text) == 'string' then
        return item.text
    end
    return vim.inspect(item, { newline = ' ', indent = '' })
end

-- Default match --------------------------------------------------------------

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3031
---@param inds integer[]
---@param stritems any
---@param query string[]
---@return [integer, integer, integer][]?
---@return 'useall' | 'fuzzy' | 'exact'
---@return string[] query
H.match_filter = function(inds, stritems, query)
    -- 'abc' and '*abc' - fuzzy; "'abc" and 'a' - exact substring;
    -- 'ab c' - grouped fuzzy; '^abc' and 'abc$' - exact substring at start/end.
    local is_fuzzy_forced, is_exact_plain, is_exact_start, is_exact_end =
        query[1] == '*', query[1] == "'", query[1] == '^', query[#query] == '$'
    local is_grouped, grouped_parts = H.match_query_group(query)

    if is_fuzzy_forced or is_exact_plain or is_exact_start or is_exact_end then
        local start_offset = (
            is_fuzzy_forced
            or is_exact_plain
            or is_exact_start
        )
                and 2
            or 1
        local end_offset = #query
            - (
                (
                        not is_fuzzy_forced
                        and not is_exact_plain
                        and is_exact_end
                    )
                    and 1
                or 0
            )
        query = vim.list_slice(query, start_offset, end_offset)
    elseif is_grouped then
        query = grouped_parts
    end

    if #query == 0 then return {}, 'useall', query end

    local is_fuzzy_plain = not (
            is_exact_plain
            or is_exact_start
            or is_exact_end
        ) and #query > 1
    if is_fuzzy_forced or is_fuzzy_plain then
        return H.match_filter_fuzzy(inds, stritems, query), 'fuzzy', query
    end

    local prefix = is_exact_start and '^' or ''
    local suffix = is_exact_end and '$' or ''
    local pattern = prefix .. vim.pesc(table.concat(query)) .. suffix

    return H.match_filter_exact(inds, stritems, query, pattern), 'exact', query
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3058
---@param inds number[]
---@param stritems string[]
---@param _query string[]
---@param pattern string
---@return [integer, integer,integer][]?
---@diagnostic disable-next-line: unused-local
H.match_filter_exact = function(inds, stritems, _query, pattern)
    local match_single = H.match_filter_exact_single
    local poke_picker =
        H.poke_picker_throttle(require('mini.pick').get_querytick())
    local match_data = {}
    for _, ind in ipairs(inds) do
        if not poke_picker() then return nil end
        local data = match_single(stritems[ind], ind, pattern)
        if data ~= nil then table.insert(match_data, data) end
    end

    return match_data
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3071
---@param candidate string
---@param index number
---@param pattern string
---@return [integer, integer, integer]?
H.match_filter_exact_single = function(candidate, index, pattern)
    local start = string.find(candidate, pattern)
    if start == nil then return nil end

    return { 0, start, index }
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3078
---@param match_data [integer, integer, integer][]
---@param query string[]
---@return [integer?, integer?][][]
H.match_ranges_exact = function(match_data, query)
    -- All matches have same match ranges relative to match start
    local cur_start, rel_ranges = 0, {}
    for i = 1, #query do
        rel_ranges[i] = { cur_start, cur_start + query[i]:len() - 1 }
        cur_start = rel_ranges[i][2] + 1
    end

    ---@type [integer?, integer?][][]
    local res = {}
    for i = 1, #match_data do
        local start = match_data[i][2]
        local ranges = {}
        for _, rel_range in ipairs(rel_ranges) do
            table.insert(ranges, { start + rel_range[1], start + rel_range[2] })
        end
        res[i] = ranges
    end

    return res
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3095
---@param inds integer[]
---@param stritems string[]
---@param query string[]
---@return [integer, integer, integer][]?
H.match_filter_fuzzy = function(inds, stritems, query)
    local match_single = H.match_filter_fuzzy_single
    local find_query = H.match_find_query
    local poke_picker =
        H.poke_picker_throttle(require('mini.pick').get_querytick())
    local match_data = {}
    for _, ind in ipairs(inds) do
        if not poke_picker() then return nil end
        local data = match_single(stritems[ind], ind, query, find_query)
        if data ~= nil then table.insert(match_data, data) end
    end
    return match_data
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3107
---@param candidate string
---@param index number
---@param query string[]
---@param find_query fun(candidate: string, query: string[], init: number): integer?, integer?
---@return [integer, integer, integer][]?
H.match_filter_fuzzy_single = function(candidate, index, query, find_query)
    -- Search for query chars match positions with the following properties:
    -- - All are present in `candidate` in the same order.
    -- - Has smallest width among all such match positions.
    -- - Among same width has smallest first match.

    -- Search forward to find matching positions with left-most last char match
    local first, last = find_query(candidate, query, 1)
    if first == nil then return nil end
    if first == last then return { 0, first, index, { first } } end

    -- NOTE: This approach doesn't iterate **all** query matches. It is fine for
    -- width optimization but maybe not for more (like contiguous groups number).
    -- Example: for query {'a', 'b', 'c'} candidate 'aaxbbbc' will be matched as
    -- having 3 groups (indexes 2, 4, 7) but correct one is 2 groups (2, 6, 7).

    -- Iteratively try to find better matches by advancing last match
    local best_first, best_last, best_width = first, last, last - first
    while last do
        local width = last - first
        if width < best_width then
            best_first, best_last, best_width = first, last, width
        end

        first, last = find_query(candidate, query, first + 1)
    end

    -- NOTE: No field names is not clear code, but consistently better performant
    return { best_last - best_first, best_first, index }
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3138
---@param match_data [integer, integer, integer][]
---@param query string[]
---@param stritems string[]
---@return [integer?, integer?][][]
H.match_ranges_fuzzy = function(match_data, query, stritems)
    ---@type [integer?, integer?][][]
    local res = {}
    local n_query = #query
    local query_lens = vim.tbl_map(string.len, query)

    for i_match, data in ipairs(match_data) do
        local s = stritems[data[3]]
        ---@type integer?
        local from = data[2]
        ---@type integer?
        local to = data[2] + query_lens[1] - 1
        ---@type [integer?, integer?][]
        local ranges = { { from, to } }
        for j_query = 2, n_query do
            from, to = string.find(s, query[j_query], to + 1, true)
            ranges[j_query] = { from, to }
        end
        res[i_match] = ranges
    end
    return res
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3152
---@param s string
---@param query string[]
---@param init number
---@return integer?
---@return integer?
H.match_find_query = function(s, query, init)
    local first, to = string.find(s, query[1], init, true)
    if first == nil then return nil, nil end

    -- Both `first` and `last` indicate the start byte of first and last match

    ---@type integer?
    local last = first
    for i = 2, #query do
        last, to = string.find(s, query[i], to + 1, true)
        if not last then return nil, nil end
    end
    return first, last
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3165
---@param query string[]
---@return boolean
---@return string[]
H.match_query_group = function(query)
    local parts = { {} }
    for _, x in ipairs(query) do
        local is_whitespace = x:find('^%s+$') ~= nil
        if is_whitespace then table.insert(parts, {}) end
        if not is_whitespace then table.insert(parts[#parts], x) end
    end
    return #parts > 1, vim.tbl_map(table.concat, parts)
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3175
---@param match_data [integer, integer, integer][]
---@return integer[]?
H.match_sort = function(match_data)
    -- Spread indexes in width-start buckets
    local buckets, max_width, width_max_start = {}, 0, {}
    for i = 1, #match_data do
        local data, width, start =
            match_data[i], match_data[i][1], match_data[i][2]
        local buck_width = buckets[width] or {}
        local buck_start = buck_width[start] or {}
        table.insert(buck_start, data[3])
        buck_width[start] = buck_start
        buckets[width] = buck_width

        max_width = math.max(max_width, width)
        width_max_start[width] = math.max(width_max_start[width] or 0, start)
    end

    -- Sort index in place (to make stable sort) within buckets
    local poke_picker =
        H.poke_picker_throttle(require('mini.pick').get_querytick())
    for _, buck_width in pairs(buckets) do
        for _, buck_start in pairs(buck_width) do
            if not poke_picker() then return nil end
            table.sort(buck_start)
        end
    end

    -- Gather indexes back in order
    local res = {}
    for width = 0, max_width do
        local buck_width = buckets[width]
        for start = 1, (width_max_start[width] or 0) do
            local buck_start = buck_width[start] or {}
            for i = 1, #buck_start do
                table.insert(res, buck_start[i])
            end
        end
    end

    return res
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3214
---@param match_data [integer, integer, integer][]
---@return integer[]
H.match_no_sort = function(match_data)
    local ret = {}
    for _, data in ipairs(match_data) do
        table.insert(ret, data[3])
    end
    return ret
end

-- Default show ---------------------------------------------------------------

---Gets the icon for the item
---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3219
---@param item MyPickItem item
---@param icons table
---@return table
H.get_icon = function(item, icons)
    local item_data = H.parse_item(item)
    local path = item_data.path or item_data.text or ''
    local path_type = H.get_fs_type(path)
    if path_type == 'none' then
        return { text = icons.none, hl = 'MiniPickNormal' }
    end

    local category = path_type == 'directory' and 'directory' or 'file'
    local icon, hl = require('mini.icons').get(category, path)
    return { text = icon .. ' ', hl = hl }
end

-- Items helpers for default functions ----------------------------------------

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3245
---@param item MyPickItem
---@return MyPickBufferItem | MyPickFilePathItem | MyPickDirectoryPathItem | MyPickEmptyItem
H.parse_item = function(item)
    -- Try parsing table item first
    if type(item) == 'table' then return H.parse_item_table(item) end

    -- Parse item's string representation
    local stritem = H.item_to_string(item)

    -- - Buffer
    local ok, numitem = pcall(tonumber, stritem)
    if
        ok
        and numitem ~= nil
        and type(numitem) == 'number'
        and vim.api.nvim_buf_is_valid(numitem)
    then
        ---@type MyPickBufferItem
        return { type = 'buffer', buf_id = numitem }
    end

    if type(item) ~= 'string' or item == '' then return {} end

    -- File or Directory
    local path_type, path, lnum, col, rest = H.parse_path(stritem)
    if path_type ~= 'none' then
        return {
            type = path_type,
            path = path,
            lnum = lnum,
            col = col,
            text = rest,
        }
    end

    return {}
end

---Normalizes item
---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3263
---@param item MyPickItemTable
---@return MyPickBufferItem | MyPickFilePathItem | MyPickDirectoryPathItem | MyPickEmptyItem
H.parse_item_table = function(item)
    -- Buffer
    local buf_id = item.bufnr or item.buf_id or item.buf
    if type(buf_id) == 'number' and vim.api.nvim_buf_is_valid(buf_id) then
        return {
            type = 'buffer',
            buf_id = buf_id,
            path = item.path or vim.api.nvim_buf_get_name(buf_id),
            lnum = item.lnum,
            end_lnum = item.end_lnum,
            col = item.col,
            end_col = item.end_col,
            text = item.text,
        }
    end

    -- File or Directory
    if type(item.path) == 'string' then
        local path = H.expand_home(item.path)
        local path_type = H.get_fs_type(path)
        if path_type == 'file' or path_type == 'uri' then
            return {
                type = path_type,
                path = path,
                lnum = item.lnum,
                end_lnum = item.end_lnum,
                col = item.col,
                end_col = item.end_col,
                text = item.text,
            }
        end

        if path_type == 'directory' then
            return { type = 'directory', path = path }
        end
    end

    return {}
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3296
---@param x string
---@return MyPickFsType
---@return string
---@return number?
---@return number?
---@return string
H.parse_path = function(x)
    if type(x) ~= 'string' or x == '' then error('invalid input') end
    -- Allow inputs like 'aa/bb', 'aa-5'. Also allow inputs for line/position
    -- separated by null character:
    -- - 'aa/bb\00010' (line 10).
    -- - 'aa/bb\00010\0005' (line 10, col 5).
    -- - 'aa/bb\00010\0005\000xx' (line 10, col 5, with "xx" description).
    local location_pattern = '()%z(%d+)%z?(%d*)%z?(.*)$'
    local from, lnum, col, rest = x:match(location_pattern)
    local path = x:sub(1, (from or 0) - 1)
    path = H.expand_home(path)

    -- Verify that path is real
    local path_type = H.get_fs_type(path)
    if path_type == 'none' and path ~= '' then
        local cwd = not require('mini.pick').is_picker_active()
                and vim.fn.getcwd()
            or require('mini.pick').get_picker_opts().source.cwd
        path = string.format('%s/%s', cwd, path)
        path_type = H.get_fs_type(path)
    end

    return path_type, path, tonumber(lnum), tonumber(col), rest or ''
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3319
---@param path string
---@return MyPickFsType
H.get_fs_type = function(path)
    if path == '' then return 'none' end
    -- NOTE: requires resolved `path` (like no `~` for `/home/user`, etc.)
    if vim.fn.filereadable(path) == 1 then return 'file' end
    if vim.fn.isdirectory(path) == 1 then return 'directory' end
    if H.parse_uri(path) ~= nil then return 'uri' end
    return 'none'
end

-- Builtins -------------------------------------------------------------------

---Determines the default file search tool
---
---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3503
---@return MyFindToolEnum
H.files_get_tool = function()
    if vim.fn.executable('rg') == 1 then return 'rg' end
    if vim.fn.executable('fd') == 1 then return 'fd' end
    if vim.fn.executable('git') == 1 then return 'git' end
    return 'fallback'
end

---Gets the command for the tool
---@param tool MyFindToolEnum
---@param rg_tool_opts EvaluatedRgToolOpts
---@return string[]
H.files_get_command = function(tool, rg_tool_opts)
    if tool == 'rg' then
        local command = { 'rg', '--files', '--color=never' }
        if rg_tool_opts.show_hidden then table.insert(command, '--hidden') end

        if rg_tool_opts.ignore_vcs then
            table.insert(command, '--ignore-vcs')
        end
        for _, g in ipairs(rg_tool_opts.globs) do
            table.insert(command, '--glob')
            -- NOTE: no `*` as default is important to not "override" ignoring files
            table.insert(command, g)
        end
        return command
    end
    if tool == 'fd' then return { 'fd', '--type=f', '--color=never' } end
    if tool == 'git' then
        return {
            'git',
            '-c',
            'core.quotepath=false',
            'ls-files',
            '--cached',
            '--others',
            '--exclude-standard',
        }
    end
    error([[Wrong 'tool' for `files` builtin.]], 0)
end

---Fallback file search that uses lua to search the dir instead of offloading
---to a search tool like ripgrep
---
---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3520
---@param cwd string
H.files_fallback_items = function(cwd)
    local poke_picker = H.poke_picker_throttle()
    local f = function()
        local items = {}
        for path, path_type in vim.fs.dir(cwd, { depth = math.huge }) do
            if not poke_picker() then return end
            if
                path_type == 'file'
                and H.is_file_text(string.format('%s/%s', cwd, path))
            then
                table.insert(items, path)
            end
        end
        require('mini.pick').set_picker_items(items)
    end

    vim.schedule(coroutine.wrap(f))
end

---Determines the default grep search tool
---
---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3534
---@return MyGrepToolEnum?
H.grep_get_tool = function()
    if vim.fn.executable('rg') == 1 then return 'rg' end
    if vim.fn.executable('git') == 1 then return 'git' end
    return nil
end

---Constructs the grep command
---from https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3541
---@param tool MyGrepToolEnum
---@param pattern string
---@param globs string[]
---@param method MyGrepMethod
---@param case_method MyCaseMethod
---@return string[] command as array of argument strings
H.grep_get_command = function(tool, pattern, globs, method, case_method)
    if tool == 'rg' then
        local res = {
            'rg',
            '--column',
            '--line-number',
            '--no-heading',
            '--field-match-separator',
            '\\x00',
            '--color=never',
        }
        table.insert(
            res,
            method == 'regex' and '--no-fixed-strings' or '--fixed-strings'
        )
        for _, g in ipairs(globs) do
            table.insert(res, '--glob')
            -- NOTE: no `*` as default is important to not "override" ignoring files
            table.insert(res, g)
        end
        if case_method == 'ignorecase' then
            vim.list_extend(res, { '--ignore-case' })
        elseif case_method == 'strictcase' then
            vim.list_extend(res, { '--case-sensitive' })
        elseif case_method == 'smartcase' then
            vim.list_extend(res, { '--smart-case' })
        else
            error('invalid case_method')
        end

        vim.list_extend(res, { '--', pattern })
        return res
    end
    if tool == 'git' then
        local res = {
            'git',
            'grep',
            '--column',
            '--line-number',
            '--null',
            '--color=never',
            '-e',
            pattern,
            '--',
            unpack(globs),
        }

        if case_method == 'ignorecase' then
            table.insert(res, 6, '--ignore-case')
        elseif case_method == 'strictcase' then
            --don't need to add any arguments for this
        elseif case_method == 'smartcase' then
            if pattern:find('%u') ~= nil then
                -- when smart case and pattern has capital letter switch to strictcase
            else
                -- when smart case and pattern has capital letter switch to ignore case
                table.insert(res, 6, '--ignore-case')
            end
        else
            error('invalid case_method')
        end

        if method == 'plain' then table.insert(res, 7, '--fixed-strings') end
        return res
    end
    error([[Wrong 'tool' for `grep` builtin.]], 0)
end

-- Async ----------------------------------------------------------------------

---Throttles the picker
---
---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3595
---@param querytick_ref number?
---@return function
H.poke_picker_throttle = function(querytick_ref)
    -- Allow calling this even if no picker is active
    if not require('mini.pick').is_picker_active() then
        return function() return true end
    end

    local latest_time, dont_check_querytick =
        vim.uv.hrtime(), querytick_ref == nil
    local threshold = 1000000
        * require('mini.pick').get_picker_opts().delay.async
    local hrtime = vim.uv.hrtime
    local poke_is_picker_active = require('mini.pick').poke_is_picker_active
    return function()
        local now = hrtime()
        if (now - latest_time) < threshold then return true end
        latest_time = now
        -- Return positive if picker is active and no query updates (if asked)
        return poke_is_picker_active()
            and (
                dont_check_querytick
                or querytick_ref == require('mini.pick').get_querytick()
            )
    end
end

-- Utilities ------------------------------------------------------------------

---Checks if value is an array of the ref_type
---
---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3643
---@param x any
---@param ref_type type
---@return boolean
H.is_array_of = function(x, ref_type)
    if not vim.islist(x) then return false end
    for i = 1, #x do
        if type(x[i]) ~= ref_type then return false end
    end
    return true
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3684
---@param x any
---@return any
H.expandcmd = function(x)
    local ok, res = pcall(vim.fn.expandcmd, x)
    return ok and res or x
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3720
H.tolower = (function()
    -- Cache `tolower` for speed
    local tolower = vim.fn.tolower
    return function(x)
        -- `vim.fn.tolower` can throw errors on bad string (like with '\0')
        local ok, res = pcall(tolower, x)
        return ok and res or string.lower(x)
    end
end)()

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3768
---@param arr integer[]
---@return string[]
H.seq_along = function(arr)
    local res = {}
    for i = 1, #arr do
        table.insert(res, i)
    end
    return res
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3789
---@param path string
---@return boolean?
H.is_file_text = function(path)
    local fd = vim.uv.fs_open(path, 'r', 1)
    if fd == nil then return nil end
    local is_text = vim.uv.fs_read(fd, 1024):find('\0') == nil
    vim.uv.fs_close(fd)
    return is_text
end

---Normalizes the path as a full_path
---
---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3797
---@param path string
---@return string
H.full_path = function(path)
    return (vim.fn.fnamemodify(path, ':p'):gsub('(.)/$', '%1'))
end
if H.is_windows then
    H.full_path = function(path)
        return (vim.fn.fnamemodify(path, ':p'):gsub('(.)[\\/]$', '%1'))
    end
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3802
---@param path string
---@return string
H.expand_home = function(path)
    return path:sub(1, 1) == '~'
            and ((vim.uv.os_homedir() or '~') .. path:sub(2))
        or path
end

---From https://github.com/nvim-mini/mini.pick/blob/fda834789d64858c15e2a875770b3fca17c3d10c/lua/mini/pick.lua#L3804
---@param x string
---@return string?
H.parse_uri = function(x)
    local ok, path = pcall(vim.uri_to_fname, x)
    if not ok then return nil end
    -- Don't accept Windows paths with volume letter as URI
    if H.is_windows and x:find('^%a:') ~= nil and path:find('^%a:') ~= nil then
        return nil
    end
    return path
end

-------------------------------------------------------------------------------
---Default match and show

---Override for require('mini.pick').default_match
---
---Note: use this for any picker that calculates the item list once
---(aka don't use for grep_live because that one filters live using ripgrep
---rerunning ripgrep on each change to the prompt)
---
---Behaves like the default_match case matching is determinedc by opts.case_method
---The old default match would only smart match
---when
---```lua
---     vim.o.ignorecase = true
---     vim.o.smartcase = true
---```
---but I don't like those combination of options outside of my pickers so I had
---to override this.
---
---Note: This is meant to be paired with my H.my_default_show
---so that capital letters matched by this matcher also
---get highlighted in the picker list
---
---@param stritems string[] Array of all stritems.
---@param inds integer[] Array of `stritems` indexes to match. All of them should point
---   at string elements of `stritems`. No check is done for performance reasons.
---@param query string[] Array of strings.
---@param opts? MyPickDefaultMatchOpts
---
---@return integer[]|nil Depending on whether computation is synchronous (either `opts.sync`
---   is `true` or there is an active picker):
---   - If yes, array of `stritems` indexes matching the `query` (from best to worst).
---   - If no, `nil` is returned with |require('mini.pick').set_picker_match_inds()| used later.
function H.default_match(stritems, inds, query, opts)
    local prompt = table.concat(query)

    opts = opts or {}
    ---@type MyCaseMethod
    local case_method = opts.case_method or 'smartcase'

    local is_strictcase = case_method == 'strictcase'
        or case_method == 'smartcase' and prompt:match('%u') ~= nil

    if is_strictcase then
        ---@type integer[]|nil
        return require('mini.pick').default_match(stritems, inds, query, opts)
    end

    local lower_items = {}
    for i, s in ipairs(stritems) do
        lower_items[i] = s:lower()
    end

    local lower_query = {}
    for i, ch in ipairs(query) do
        lower_query[i] = ch:lower()
    end

    ---@type integer[]|nil
    return require('mini.pick').default_match(
        lower_items,
        inds,
        lower_query,
        opts
    )
end

--- Show items in a buffer and highlight parts that actually match query (assuming
--- match is done with |MiniPick.default_match()|). Lines are computed based on
--- the |MiniPick-source.items-stritems|.
---
--- Uses the following highlight groups (see |mini.pick| for their description):
---
--- - `MiniPickIconDirectory`
--- - `MiniPickIconFile`
--- - `MiniPickMatchCurrent`
--- - `MiniPickMatchMarked`
--- - `MiniPickMatchRanges`
---
---@param buf_id number Identifier of target buffer.
---@param items MyPickItem[] Array of items to show.
---@param query string[] Array of character strings representing query.
---@param opts MyShowOpt|nil Options. Possible fields:
function H.my_default_show(buf_id, items, query, opts)
    local default_icons = { directory = ' ', file = ' ', none = '  ' }

    opts = opts or {}
    local icons = vim.tbl_deep_extend('force', default_icons, opts.icons or {})
    local case_method = opts.case_method or 'smartcase'
    local show_icons = opts.show_icons or false
    local match_type = opts.match_type or 'dynamic'

    -- Compute and set lines. Compute prefix based on the whole items to allow
    -- separate `text` and `path` table fields (preferring second one).
    local get_prefix_data = show_icons
            and function(item) return H.get_icon(item, icons) end
        or function() return { text = '' } end
    local prefix_data = vim.tbl_map(get_prefix_data, items)

    local tab_spaces = string.rep(' ', vim.o.tabstop)

    ---@type string[]
    local lines = {}
    for _, item in ipairs(items) do
        local line = H.item_to_string(item)
        line = line:gsub('%z', '│'):gsub('[\r\n]', ' '):gsub('\t', tab_spaces)
        table.insert(lines, line)
    end

    local lines_to_show = {}
    for i, l in ipairs(lines) do
        lines_to_show[i] = prefix_data[i].text .. l
    end

    pcall(vim.api.nvim_buf_set_lines, buf_id, 0, -1, false, lines_to_show)

    -- Extract match ranges
    local ns_id = vim.api.nvim_create_namespace('MiniPickRanges')
    pcall(vim.api.nvim_buf_clear_namespace, buf_id, ns_id, 0, -1)

    ---@param q string[]
    ---@return boolean
    local function is_prompt_lowercase(q)
        local prompt = table.concat(q)
        return prompt == vim.fn.tolower(prompt)
    end

    if
        case_method == 'ignorecase'
        or (case_method == 'smartcase' and is_prompt_lowercase(query))
    then
        ---@type string[]
        lines = vim.tbl_map(H.tolower, lines)
        ---@type string[]
        query = vim.tbl_map(H.tolower, query)
    end

    ---@type [integer, integer, integer][]?
    local match_data = nil
    local query_adjusted = query
    local inds = H.seq_along(lines)
    if match_type == 'dynamic' then
        match_data, match_type, query_adjusted =
            H.match_filter(inds, lines, query)
    elseif match_type == 'exact' then
        local pattern = vim.pesc(table.concat(query))
        match_data = H.match_filter_exact(inds, lines, query, pattern)
    elseif match_type == 'fuzzy' then
        match_data = H.match_filter_fuzzy(inds, lines, query)
    elseif match_type == 'regex' then
        --TODO currently uses lua regex but this might not be correct for ripgrep
        local pattern = table.concat(query)
        match_data = H.match_filter_exact(inds, lines, query, pattern)
    elseif match_type == 'useall' then
        match_data = {}
    end

    if match_data == nil then return end

    local match_ranges_fun = match_type == 'fuzzy' and H.match_ranges_fuzzy
        or H.match_ranges_exact
    local match_ranges = match_ranges_fun(match_data, query_adjusted, lines)

    -- Place range highlights accounting for possible shift due to prefixes
    local extmark_opts = {
        hl_group = 'MiniPickMatchRanges',
        hl_mode = 'combine',
        priority = 200,
    }
    for i = 1, #match_data do
        local row, ranges = match_data[i][3], match_ranges[i]
        local start_offset = prefix_data[row].text:len()
        for _, range in ipairs(ranges) do
            extmark_opts.end_row, extmark_opts.end_col =
                row - 1, start_offset + range[2]
            pcall(
                vim.api.nvim_buf_set_extmark,
                buf_id,
                ns_id,
                row - 1,
                start_offset + range[1] - 1,
                extmark_opts
            )
        end
    end

    -- Highlight prefixes
    if not opts.show_icons then return end
    local icon_extmark_opts = { hl_mode = 'combine', priority = 200 }
    for i = 1, #prefix_data do
        icon_extmark_opts.hl_group = prefix_data[i].hl
        icon_extmark_opts.end_row, icon_extmark_opts.end_col =
            i - 1, prefix_data[i].text:len()
        pcall(
            vim.api.nvim_buf_set_extmark,
            buf_id,
            ns_id,
            i - 1,
            0,
            icon_extmark_opts
        )
    end
end

return H
