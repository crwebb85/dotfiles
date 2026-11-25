local M = {}

-------------------------------------------------------------------------------
---jsonls commands

local function sort_json(_)
    vim.notify(
        'I have not implemented sorting json keys. I plan to use treesitter to do this',
        vim.log.levels.WARN
    )
end

-------------------------------------------------------------------------------
--- rust-analyzer commands

local function create_debug_args(runnable_args)
    local cargo_args = runnable_args.cargoArgs

    if cargo_args[1] == 'run' then
        cargo_args[1] = 'build'
    elseif cargo_args[1] == 'test' then
        table.insert(cargo_args, 2, '--no-run')
    end

    table.insert(cargo_args, '--message-format=json')

    for _, value in ipairs(runnable_args.cargoExtraArgs or {}) do
        table.insert(cargo_args, value)
    end
    local exec_args = {}
    if not vim.tbl_isempty(runnable_args.executableArgs) then
        table.insert(exec_args, '--')
        table.insert(cargo_args, '--')
        for _, value in ipairs(runnable_args.executableArgs) do
            table.insert(exec_args, value)
            table.insert(cargo_args, value)
        end
    end
    return cargo_args, exec_args
end

local function debug_command(args, rust_debug_adapter)
    rust_debug_adapter = rust_debug_adapter or 'codelldb'

    local cargo_args, exec_args = create_debug_args(args)

    local task = require('overseer').new_task({
        cmd = 'cargo',
        args = cargo_args,
        cwd = args.workspaceRoot,
        components = {
            --Note since the output is a json object on each line I can't really use
            --an errorformat to add build errors to the quickfix list. I would need to
            --add a custom component which I haven't yet done.
            {
                'dap.cargo_run_dap_results',
                exec_args = exec_args,
                cwd = args.workspaceRoot,
                rust_debug_adapter = rust_debug_adapter,
            },
            'default',
        },
    })
    task:start()
end

local is_setup = false
function M.setup_command_handlers()
    if is_setup then return end
    is_setup = true

    vim.lsp.commands['json.sort'] = sort_json

    vim.lsp.commands['rust-analyzer.debugSingle'] = function(command)
        debug_command(command.arguments[1].args)
    end
end
return M
