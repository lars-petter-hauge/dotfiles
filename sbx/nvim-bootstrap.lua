-- Bakes nvim's mason packages and treesitter parsers into the sandbox image, so
-- that a new sandbox starts with a working editor without downloading them.
--
-- Needed because these installs are started in the background and are cut off
-- when a headless nvim exits; LSP servers are not installed headless at all.
-- Run with `nvim -l` so that any failure here fails the image build.
--
-- The parsers are likely in a racecondition with nvim itself, leading to a failure
-- unless we wait yet again even after "install" is called. This is specific for CI
-- only. Yes, there is a lot of redundant waiting in this script, yes I would like
-- to avoid it

local opts = require("lazyvim.util").opts

-- LazyVim only hands LSP servers to mason if the registry knows them, so the
-- registry must be downloaded before nvim-lspconfig is loaded.
require("lazy").load({ plugins = { "mason.nvim" } })
local registry = require("mason-registry")
registry.refresh()

-- Lazy-loaded plugins: loading them registers the LSP servers with mason and
-- configures the debug adapters.
require("lazy").load({ plugins = { "nvim-lspconfig", "nvim-dap" } })

-- LSP servers and tools from the nvim config, as mason package names.
local to_package = require("mason-lspconfig.mappings").get_mason_map().lspconfig_to_package
local packages = vim.tbl_map(function(server)
	return to_package[server]
end, require("mason-lspconfig.settings").current.ensure_installed)
vim.list_extend(packages, opts("mason.nvim").ensure_installed)

-- Debug adapters configured in nvim-dap, as mason package names.
local dap_to_package = require("mason-nvim-dap.mappings.source").nvim_dap_to_package
for adapter in pairs(require("dap").adapters) do
	table.insert(packages, dap_to_package[adapter])
end
-- Required to compile the treesitter parsers.
if vim.fn.executable("tree-sitter") == 0 then
	table.insert(packages, "tree-sitter-cli")
end

local function missing(names, is_installed)
	names = names or packages
	is_installed = is_installed or registry.is_installed
	return vim.tbl_filter(function(name)
		return not is_installed(name)
	end, names)
end

local function installing()
	return vim.iter(registry.get_all_packages()):any(function(pkg)
		return pkg:is_installing()
	end)
end

-- Let installs started by LazyVim finish, then install what is still missing.
-- MasonInstall blocks when headless; its result is checked at the end.
vim.wait(600000, function()
	return not installing()
end, 500)

if #missing() > 0 then
	pcall(vim.cmd, "MasonInstall " .. table.concat(missing(), " "))
end

local parsers = opts("nvim-treesitter").ensure_installed

local function missing_parsers()
	local installed = require("nvim-treesitter").get_installed()
	return missing(parsers, function(lang)
		return vim.list_contains(installed, lang)
	end)
end

-- install() can return early while parsers are still being installed by
-- another installer, so wait for the parsers themselves.
require("nvim-treesitter").install(parsers):wait(1800000)
vim.wait(1800000, function()
	return #missing_parsers() == 0
end, 500)

if #missing() > 0 or #missing_parsers() > 0 then
	io.stderr:write("Mason packages not installed: " .. table.concat(missing(), ", ") .. "\n")
	io.stderr:write("Treesitter parsers not installed: " .. table.concat(missing_parsers(), ", ") .. "\n")
	vim.cmd("cquit")
end
