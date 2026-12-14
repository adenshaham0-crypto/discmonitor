--!strict
-- Every remote the game uses. Net.setupServer() creates exactly these; nothing else may be created at runtime.
return {
	events = {
		"StateSync", -- server -> client: (patch: {[string]: any}, removedKeys: {string})
		"Toast", -- server -> client: (text: string, kind: string?)
		"PromptPurchase", -- client -> server: (kind: "pass" | "product", key: string)
	},
	functions = {
		"GetState", -- client -> server: () -> {[string]: any}
	},
}
