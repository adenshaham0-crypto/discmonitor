--!strict
-- Deterministic virtual-time scheduler built on plain Luau coroutines.
--
-- Nothing here touches real time or @lune/task.  Time only moves when the harness advances the shared clock; the
-- scheduler then resumes whatever became due.  It also owns the notion of "current execution context" (server or one
-- client): every thread remembers the context it was created in and every resume restores it, so context is correct
-- after yields, inside signal handlers and inside task callbacks.

local Errors = require("./Errors")

local Scheduler: any = {}
Scheduler.__index = Scheduler

export type Context = { kind: string, name: string, dead: boolean, [string]: any }
export type Failure = { value: any, traceback: string }

-- Returned (instead of raised) by a thread body that failed, so the error never crosses coroutine.resume, where Lune
-- would stringify it and append its own traceback.
local FAILED: any = table.freeze({ "thread failed" })
local CANCELLED: any = table.freeze({ value = "cannot resume dead coroutine", traceback = "" })

-- A runaway defer loop is reported instead of hanging the test run.
local MAX_DEFERRED_PER_FLUSH = 100000

function Scheduler.new(clock: { now: number }, report: (ctx: Context?, value: any, traceback: string) -> ()): any
	local self: any = setmetatable({}, Scheduler)
	self.clock = clock
	self.report = report
	self.current = nil :: Context? -- context of the code that is running right now
	self.depth = 0 -- how many harness-managed resumes are on the Lua stack
	self.frame = 0
	self.signalBehavior = "Immediate" -- or "Deferred" (Workspace.SignalBehavior)
	self.threads = setmetatable({}, { __mode = "k" }) -- thread -> info
	self.heap = {} -- timers ordered by (at, seq)
	self.seq = 0
	self.deferred = {}
	self.deferredHead = 1
	self.flushing = false
	return self
end

-- Threads --------------------------------------------------------------------------------------------------------

local function errorHandler(err: any): any
	-- Runs at the error site, so the traceback still has the failing frames.
	return { value = Errors.clean(err), traceback = Errors.traceback(2) }
end

local function settle(info: any, ok: boolean, ...: any): ...any
	if ok then
		local onDone: any = info.onDone
		if onDone then
			info.onDone = nil
			onDone(true, ...)
		end
		return ...
	end
	return FAILED, (...)
end

-- Creates a suspended thread bound to `ctx`.  opts.onDone(ok, ...) is called once when the body returns or fails;
-- opts.silent keeps a failure out of the error log (the caller handles it).
function Scheduler.create(self: any, ctx: Context?, fn: (...any) -> ...any, opts: { onDone: any?, silent: boolean? }?): thread
	local info: any = { ctx = ctx, onDone = opts and opts.onDone, silent = opts and opts.silent }
	local thread = coroutine.create(function(...: any): ...any
		return settle(info, xpcall(fn, errorHandler, ...))
	end)
	self.threads[thread] = info
	return thread
end

local function afterResume(self: any, thread: thread, previous: Context?, ok: boolean, first: any, ...: any): (boolean, ...any)
	self.depth -= 1
	self.current = previous
	if not ok then
		-- Only reachable for coroutines the harness did not create; Lune has already stringified the error.
		return false, { value = Errors.clean(first), traceback = Errors.traceback(thread) }
	end
	if first == FAILED then
		return false, (...)
	end
	return true, first, ...
end

-- Resumes a thread in its own context.  Returns true plus the yielded/returned values, or false plus a Failure.
-- Does not report failures: see run().
function Scheduler.resume(self: any, thread: thread, ...: any): (boolean, ...any)
	local info: any = self.threads[thread]
	if info == nil then
		-- A coroutine made outside the harness (e.g. by scenario code): adopt it into the current context.
		info = { ctx = self.current }
		self.threads[thread] = info
	end
	if info.cancelled or (info.ctx ~= nil and info.ctx.dead) then
		return false, CANCELLED
	end
	if coroutine.status(thread) ~= "suspended" then
		return false, { value = `cannot resume {coroutine.status(thread)} coroutine`, traceback = "" }
	end
	if info.timer then
		-- Resumed early by someone else (task.spawn on a thread that is in task.wait): the timer must not resume
		-- it a second time.
		info.timer.cancelled = true
		info.timer = nil
	end
	local previous = self.current
	self.current = info.ctx
	self.depth += 1
	return afterResume(self, thread, previous, coroutine.resume(thread, ...))
end

local function handle(self: any, thread: thread, ok: boolean, ...: any): (boolean, ...any)
	if ok then
		return true, ...
	end
	local failure: any = ...
	if failure ~= CANCELLED then
		local info = self.threads[thread]
		local onDone = info.onDone
		if onDone then
			info.onDone = nil
			onDone(false, failure)
		end
		if not info.silent then
			self.report(info.ctx, failure.value, failure.traceback)
		end
	end
	return false, failure
end

-- Resumes a thread the way the Roblox task scheduler does: an uncaught error is logged, never propagated.
function Scheduler.run(self: any, thread: thread, ...: any): (boolean, ...any)
	return handle(self, thread, self:resume(thread, ...))
end

-- The harness-managed thread that is executing, or an error explaining that `what` needs one.
function Scheduler.currentThread(self: any, what: string): thread
	local thread = coroutine.running()
	if self.depth == 0 or self.threads[thread] == nil then
		error(
			`{what} yields, so it can only be called from simulated code (a script, h.asServer or h.asClient). `
				.. "From a scenario's top level use h.advance(seconds) to move virtual time.",
			0
		)
	end
	return thread
end

function Scheduler.isInsideThread(self: any): boolean
	return self.depth > 0 and self.threads[coroutine.running()] ~= nil
end

-- Yields the running thread until someone calls run()/resume() on it.
function Scheduler.park(self: any): ...any
	return coroutine.yield()
end

-- Stops a thread for good (task.cancel).
function Scheduler.cancel(self: any, thread: thread)
	local status = coroutine.status(thread)
	if status == "running" or status == "normal" then
		error("cannot cancel thread", 0)
	end
	local info: any = self.threads[thread]
	if info == nil then
		info = {}
		self.threads[thread] = info
	end
	info.cancelled = true
	info.onDone = nil
	if info.timer then
		info.timer.cancelled = true
		info.timer = nil
	end
	if status == "suspended" then
		pcall(coroutine.close, thread)
	end
end

-- Timers ---------------------------------------------------------------------------------------------------------

local function less(a: any, b: any): boolean
	if a.at ~= b.at then
		return a.at < b.at
	end
	return a.seq < b.seq
end

local function heapPush(heap: { any }, entry: any)
	local index = #heap + 1
	heap[index] = entry
	while index > 1 do
		local parent = index // 2
		if less(heap[index], heap[parent]) then
			heap[index], heap[parent] = heap[parent], heap[index]
			index = parent
		else
			break
		end
	end
end

local function heapPop(heap: { any }): any
	local size = #heap
	local top = heap[1]
	heap[1] = heap[size]
	heap[size] = nil
	size -= 1
	local index = 1
	while true do
		local left, right = index * 2, index * 2 + 1
		local smallest = index
		if left <= size and less(heap[left], heap[smallest]) then
			smallest = left
		end
		if right <= size and less(heap[right], heap[smallest]) then
			smallest = right
		end
		if smallest == index then
			break
		end
		heap[index], heap[smallest] = heap[smallest], heap[index]
		index = smallest
	end
	return top
end

function Scheduler._addTimer(self: any, seconds: number, entry: any): any
	if seconds ~= seconds or seconds < 0 then
		seconds = 0
	end
	self.seq += 1
	entry.at = self.clock.now + seconds
	entry.seq = self.seq
	entry.start = self.clock.now
	-- Never resume in the frame that scheduled it: task.wait() always crosses at least one frame boundary, so the
	-- elapsed time it returns is never zero.
	entry.minFrame = self.frame + 1
	heapPush(self.heap, entry)
	return entry
end

-- task.wait: yields the running thread, returns the virtual time that actually elapsed.
function Scheduler.wait(self: any, seconds: number?): number
	local thread = self:currentThread("task.wait")
	local entry = self:_addTimer(seconds or 0, { thread = thread, wait = true })
	self.threads[thread].timer = entry
	return coroutine.yield()
end

-- Same yield for mocks that model latency; returns nothing.
function Scheduler.sleep(self: any, seconds: number, what: string?)
	local thread = self:currentThread(what or "This call")
	local entry = self:_addTimer(seconds, { thread = thread })
	self.threads[thread].timer = entry
	coroutine.yield()
end

-- task.delay
function Scheduler.delay(self: any, seconds: number, threadOrFn: any, ...: any): thread
	local thread = if type(threadOrFn) == "thread" then threadOrFn else self:create(self.current, threadOrFn)
	local entry = self:_addTimer(seconds, { thread = thread, args = table.pack(...) })
	local info = self.threads[thread]
	if info then
		info.timer = entry
	end
	return thread
end

-- Harness-internal timer: `fn` runs on the driver thread (no context) when due.  Returns a handle with .cancelled.
function Scheduler.after(self: any, seconds: number, fn: () -> ()): any
	return self:_addTimer(seconds, { fn = fn })
end

local function runInternal(self: any, fn: () -> ())
	local previous = self.current
	self.current = nil
	local ok: boolean, failure: any = xpcall(fn, errorHandler)
	self.current = previous
	if not ok then
		self.report(nil, "[harness] internal callback failed: " .. tostring(failure.value), failure.traceback)
	end
end

-- Runs every timer that is due at the current clock value.
function Scheduler.runDue(self: any)
	local heap = self.heap
	local now = self.clock.now + 1e-9
	local due: { any }, held: { any } = {}, {}
	while heap[1] ~= nil and heap[1].at <= now do
		local entry = heapPop(heap)
		if not entry.cancelled then
			if entry.minFrame > self.frame then
				table.insert(held, entry)
			else
				table.insert(due, entry)
			end
		end
	end
	for _, entry in held do
		heapPush(heap, entry)
	end
	for _, entry in due do
		if entry.cancelled then
			continue
		end
		if entry.fn then
			runInternal(self, entry.fn)
		else
			local info = self.threads[entry.thread]
			if info and info.timer == entry then
				info.timer = nil
			end
			if entry.wait then
				self:run(entry.thread, self.clock.now - entry.start)
			elseif entry.args then
				self:run(entry.thread, table.unpack(entry.args, 1, entry.args.n))
			else
				self:run(entry.thread)
			end
		end
	end
end

-- Seconds until the next timer, or nil when nothing is scheduled.
function Scheduler.nextDue(self: any): number?
	local top = self.heap[1]
	return if top then math.max(0, top.at - self.clock.now) else nil
end

-- Deferred queue -------------------------------------------------------------------------------------------------

-- task.spawn
function Scheduler.spawn(self: any, threadOrFn: any, ...: any): thread
	local thread = if type(threadOrFn) == "thread" then threadOrFn else self:create(self.current, threadOrFn)
	self:run(thread, ...)
	return thread
end

-- Runs `fn` right now in a new thread bound to `ctx`.
function Scheduler.spawnIn(self: any, ctx: Context?, fn: (...any) -> ...any, ...: any): thread
	local thread = self:create(ctx, fn)
	self:run(thread, ...)
	return thread
end

-- task.defer
function Scheduler.defer(self: any, threadOrFn: any, ...: any): thread
	local thread = if type(threadOrFn) == "thread" then threadOrFn else self:create(self.current, threadOrFn)
	table.insert(self.deferred, { thread = thread, args = table.pack(...) })
	return thread
end

-- Queues a harness callback for the next resumption point (runs on the driver thread, no context).
function Scheduler.deferInternal(self: any, fn: () -> ())
	table.insert(self.deferred, { fn = fn })
end

-- A resumption point: runs everything deferred, including what those runs defer, until the queue is empty.
function Scheduler.flush(self: any)
	if self.depth > 0 or self.flushing then
		return
	end
	self.flushing = true
	local queue = self.deferred
	local count = 0
	while self.deferredHead <= #queue do
		local entry = queue[self.deferredHead]
		queue[self.deferredHead] = nil
		self.deferredHead += 1
		count += 1
		if count > MAX_DEFERRED_PER_FLUSH then
			self.report(
				nil,
				`[harness] more than {MAX_DEFERRED_PER_FLUSH} deferred resumptions in one resumption point: `
					.. "something defers itself forever (task.defer loop or signals re-firing each other)",
				""
			)
			break
		end
		if entry.fn then
			runInternal(self, entry.fn)
		else
			self:run(entry.thread, table.unpack(entry.args, 1, entry.args.n))
		end
	end
	self.deferred = {}
	self.deferredHead = 1
	self.flushing = false
end

-- Drops every pending timer and deferred resumption (server shutdown / restart).
function Scheduler.reset(self: any)
	self.heap = {}
	self.deferred = {}
	self.deferredHead = 1
end

Scheduler.FAILED = FAILED
Scheduler.CANCELLED = CANCELLED

return Scheduler
