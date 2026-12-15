--!strict
-- ReceiptLedger: the record of developer-product purchases that have already been granted, kept inside the
-- profile as a plain array of purchase ids (`profile.receipts`).
--
-- Responsible for the one question ProcessReceipt must answer before granting anything: has this purchase
-- id been handled before? Roblox redelivers a receipt until it is acknowledged, so a grant that was saved
-- but not acknowledged comes back, and the ledger is what stops it from being granted twice.
--
-- The array comes out of a DataStore, so nothing here assumes its entries are strings: anything else is
-- simply never equal to a purchase id. `clean` is what turns a stored value into a ledger that is safe to
-- append to; a table that is not a plain array would otherwise become a mixed table, which cannot be saved.

local ReceiptLedger = {}

-- Oldest ids are dropped beyond this, which bounds the profile's size.
ReceiptLedger.MAX_ENTRIES = 250

-- The ledger held in a stored value: its non-empty string entries in their original order, without
-- duplicates, newest MAX_ENTRIES only. Returns the value itself when it is already exactly that, so a
-- healthy profile keeps its table; anything else gives a new array.
function ReceiptLedger.clean(value: any): { string }
	if type(value) ~= "table" then
		return {}
	end
	-- Every numbered entry counts, in order, even across a gap: an id dropped here could be granted twice.
	local positions: { number } = {}
	local total = 0
	for key in value do
		total += 1
		if type(key) == "number" then
			table.insert(positions, key)
		end
	end
	table.sort(positions)
	local kept: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, position in positions do
		local entry = value[position]
		if type(entry) == "string" and entry ~= "" and not seen[entry] then
			seen[entry] = true
			table.insert(kept, entry)
		end
	end
	if #kept == total and #value == total and total <= ReceiptLedger.MAX_ENTRIES then
		return value
	end
	local excess = #kept - ReceiptLedger.MAX_ENTRIES
	if excess > 0 then
		kept = table.move(kept, excess + 1, #kept, 1, {})
	end
	return kept
end

function ReceiptLedger.has(ledger: { string }, purchaseId: string): boolean
	return table.find(ledger, purchaseId) ~= nil
end

-- Appends `purchaseId` unless it is already there, then drops the oldest entries beyond MAX_ENTRIES.
function ReceiptLedger.add(ledger: { string }, purchaseId: string)
	if ReceiptLedger.has(ledger, purchaseId) then
		return
	end
	table.insert(ledger, purchaseId)
	local excess = #ledger - ReceiptLedger.MAX_ENTRIES
	if excess > 0 then
		-- One move instead of `excess` removals from the front: a stored ledger can be any length.
		table.move(ledger, excess + 1, #ledger, 1)
		for index = #ledger, #ledger - excess + 1, -1 do
			ledger[index] = nil
		end
	end
end

return ReceiptLedger
