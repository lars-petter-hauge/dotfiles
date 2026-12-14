local function setupCustomHighlightGroup()
	vim.api.nvim_command("hi clear FlashMatch")
	vim.api.nvim_command("hi clear FlashCurrent")
	vim.api.nvim_command("hi clear FlashLabel")

	vim.api.nvim_command("hi FlashMatch guibg=#4A47A3 guifg=#B8B5FF") -- Emerald background
	vim.api.nvim_command("hi FlashCurrent guibg=#456268 guifg=#D0E8F2")
	vim.api.nvim_command("hi FlashLabel guibg=#A25772 guifg=#EEF5FF")
end

local function toggleBufferByFiletype(filetype, action)
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		local buf = vim.api.nvim_win_get_buf(win)
		if vim.api.nvim_buf_get_option(buf, "filetype") == filetype then
			vim.api.nvim_win_close(win, false)
			return
		end
	end
	if type(action) == "function" then
		action()
	else
		vim.cmd(action)
	end
end

local toggleGitStatus = function()
	toggleBufferByFiletype("fugitive", "Git")
end
local toggleGutterBlame = function()
	toggleBufferByFiletype("fugitiveblame", "Git blame")
end

return {
	{
		"folke/snacks.nvim",
		opts = {
			dashboard = { enabled = false },
			indent = { enabled = false },
			input = { enabled = true },
			notifier = { enabled = false },
			scope = { enabled = false },
			scroll = { enabled = false },
			statuscolumn = { enabled = false },
			toggle = { map = LazyVim.safe_keymap_set },
			words = { enabled = false },
		},
	},
	{
		"tpope/vim-fugitive",
		keys = {
			{
				"<leader>gB",
				toggleGutterBlame,
				desc = "Toggle Git blame",
			},
			{ "<leader>gs", toggleGitStatus, desc = "Toggle Git status" },
		},
		cmd = { "Gedit", "Git", "Gsplit" },
	},
	{
		"ibhagwan/fzf-lua",
		keys = {
			{ "<leader>gc", false },
			{ "<leader>gl", "<cmd>FzfLua git_commits<CR>", desc = "Git log" },
			{ "<leader>gL", "<cmd>FzfLua git_bcommits<CR>", desc = "Git log buffer" },
			{ "<leader>gs", false },
			{
				"<leader>gS",
				function()
					return require("git.search").history_search()
				end,
				desc = "Git Search all commit body (pickaxe)",
			},
			{
				"<leader>gS",
				mode = { "v" },
				function()
					return require("git.search").line_search()
				end,
				desc = "Git search visual selection",
			},
		},
	},
	{ "tpope/vim-surround" },
	{
		"sindrets/diffview.nvim",
		cmd = { "DiffviewFileHistory", "DiffviewFileHistory %" },
		opts = {
			enhanced_diff_hl = true,
		},
		config = function(_, opts)
			require("diffview").setup(opts)
			local function ToggleDiffView(diffcommand)
				local diffview = require("diffview.lib")
				if next(diffview.views) == nil then
					vim.opt.relativenumber = false
					vim.cmd(diffcommand)
				else
					vim.cmd("DiffviewClose")
					vim.opt.relativenumber = true
				end
			end

			local ToggleDiffViewBuffer = function()
				ToggleDiffView("DiffviewOpen")
			end
			local ToggleDiffViewHistory = function()
				ToggleDiffView("DiffviewFileHistory")
			end

			vim.keymap.set("n", "<leader>gd", ToggleDiffViewBuffer, { desc = "Toggle diff view for index" })
			vim.keymap.set("n", "<leader>gD", ToggleDiffViewHistory, { desc = "Toggle Git Log with diffs" })
			vim.keymap.set("v", "<leader>gl", ":DiffviewFileHistory<CR>", { desc = "Open log for selected range" })
		end,
		lazy = false,
	},
	{
		"neovim/nvim-lspconfig",
		opts = {
			diagnostics = {
				virtual_text = {
					spacing = 4,
					source = "if_many",
					current_line = false,
					-- Only display diagnostic code (e.g. [no-matching-overload]) on lines other than current line
					-- Otherwise information on multiple lines typically hides the second message. All info is shown
					-- when cursor is on current line
					prefix = function(diagnostic)
						if diagnostic.code then
							return " ● [" .. diagnostic.code .. "]"
						end
						return "●"
					end,
					format = function(diagnostic)
						if diagnostic.code then
							return ""
						end
						return diagnostic.message:match("^([^\n]+)")
					end,
				},
				virtual_lines = {
					current_line = true,
				},
			},
			inlay_hints = {
				enabled = false,
			},
			servers = {
				lua_ls = {
					settings = {
						Lua = {
							diagnostics = {
								globals = { "vim" },
							},
						},
					},
				},
				ty = {
					autostart = true,
				},
				pyright = {
					autostart = false,
				},
				ruff = {
					init_options = {
						settings = {
							showSyntaxErrors = false,
						},
					},
				},
				ts_ls = {
					autostart = true,
				},
			},
		},
	},
	{
		"folke/flash.nvim",
		opts = {
			rainbow = {
				enabled = true,
				shade = 5,
			},
			highlight = {
				backdrop = true,
				groups = {
					match = "FlashMatch",
					current = "FlashCurrent",
					backdrop = "FlashBackdrop",
					label = "FlashLabel",
				},
			},
		},
		config = function(_, opts)
			require("flash").setup(opts)
			setupCustomHighlightGroup()
		end,
	},
	{
		"swaits/zellij-nav.nvim",
		cmd = {
			"ZellijNavigateLeft",
			"ZellijNavigateDown",
			"ZellijNavigateUp",
			"ZellijNavigateRight",
		},
		keys = {
			{ "<c-h>", "<cmd>ZellijNavigateLeft<cr>" },
			{ "<c-j>", "<cmd>ZellijNavigateDown<cr>" },
			{ "<c-k>", "<cmd>ZellijNavigateUp<cr>" },
			{ "<c-l>", "<cmd>ZellijNavigateRight<cr>" },
		},
		opts = {},
		init = function()
			vim.api.nvim_create_autocmd("VimLeave", {
				command = "silent !zellij action switch-mode normal",
			})
		end,
	},
	{
		"folke/noice.nvim",
		opts = function()
			local sig_size = { max_height = math.floor(vim.o.lines * 0.5) }

			-- The floating window for showing docstring often overwhelm the screen if
			-- the screen is small or the docstring is large. We make it dynamic instead
			vim.api.nvim_create_autocmd("VimResized", {
				callback = function()
					sig_size.max_height = math.floor(vim.o.lines * 0.5)
				end,
			})

			return {
				lsp = {
					signature = {
						opts = {
							size = sig_size,
						},
					},
				},
			}
		end,
	},
}
