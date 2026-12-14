-- Written by bxos (editor lazyvim). Every theme's colourscheme plugin is listed (lazy, not loaded) so `bxos theme set` never has to
-- clone anything while you work: the specs come from the theme files `bxos theme` keeps in ~/.config/bxos/nvim-themes/.
local dir = (os.getenv("BXOS_CONFIG_HOME") or os.getenv("XDG_CONFIG_HOME") or ((os.getenv("HOME") or "") .. "/.config")) .. "/bxos/nvim-themes"
local specs = {}
for _, file in ipairs(vim.fn.glob(dir .. "/*.lua", false, true)) do
	local ok, theme = pcall(dofile, file)
	if ok and type(theme) == "table" then
		for _, spec in ipairs(theme) do
			if type(spec) == "table" and spec[1] ~= "LazyVim/LazyVim" then
				local lazy_spec = vim.deepcopy(spec)
				lazy_spec.lazy = true
				table.insert(specs, lazy_spec)
			end
		end
	end
end
return specs
