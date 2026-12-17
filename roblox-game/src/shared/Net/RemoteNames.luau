--!strict
-- Every remote the game uses. Net.setupServer() creates exactly these; nothing else may be created at runtime.
-- The list is the "Remotes" table of the First Playable Contract. A rate limit is passed by the service that
-- registers the handler (Net.HandlerOptions); it is repeated here so the whole wire protocol reads in one place.
return {
	events = {
		"StateSync", -- server -> client: (patch: {[string]: any}, removedKeys: {string})
		"Toast", -- server -> client: (text: string, kind: string?)
		"PromptPurchase", -- client -> server: (kind: "pass" | "product", key: string); 2/s, burst 4
		"CatchStar", -- client -> server: (starId: number); 4/s, burst 8
		"DismissAway", -- client -> server: (); 1/s, burst 2
		"SetSettings", -- client -> server: (music: boolean, sounds: boolean); 2/s, burst 4 (D59)
		-- server -> client: (kind: string, payload: table?)
		--   "starCaught" { plot: number, x: number, y: number, charged: boolean, gain: number }  to everyone
		--   "auroraStart" { ends: number }
		--   "sunrise" { plot: number }
		--   "species" { id: number }  to the owner only
		"Fx",
	},
	functions = {
		"GetState", -- client -> server: () -> {[string]: any}
		"Act", -- client -> server: (action: table) -> Game.Outcome; 10/s, burst 20
		-- client -> server: (command: "play" | "done" | "home") -> Game.Outcome; 2/s, burst 4 (Round Toy R1)
		"Round",
	},
}
