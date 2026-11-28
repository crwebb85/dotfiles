--Note for some reason the default
--setting in $VIMRUNTIME\indent\indent\ps1.vim
--for smartindent is true but that is crazy because
--smartindent doesn't play nice with languages that use
--hashtags for comments since smartindent considers them C style macros
vim.bo.smartindent = false
