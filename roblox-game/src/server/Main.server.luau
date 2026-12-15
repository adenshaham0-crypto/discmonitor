--!strict
-- Server entry point: the only Script on the server. It decides the boot order and nothing else.
--
-- init() wires a service to the ones before it and must not yield; start() connects events and spawns loops.
-- Every init runs before any start, so a service may rely on everything listed above it being wired by the
-- time anything begins to happen. The order is the one in the First Playable Contract.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net.Net)

local Services = script.Parent.Services
local DataService = require(Services.DataService)
local EventsService = require(Services.EventsService)
local MonetizationService = require(Services.MonetizationService)
local StateService = require(Services.StateService)
local StoreService = require(Services.StoreService)
local WorldService = require(Services.WorldService)
local YardService = require(Services.YardService)

-- Default save data for a new player (First Playable Contract, "Save data"). The schema version is kept by the
-- envelope, and is the length of `migrations`.
local PROFILE: DataService.Config = {
	storeName = "GlowyardProfiles_v1",
	template = {
		game = false, -- false until first join, then a Game.Data table
		receipts = {}, -- owned by MonetizationService
		passGrants = {}, -- owned by MonetizationService
		products = {}, -- [productKey] = times granted
		firstJoinAt = 0,
	},
	migrations = {},
}

-- Remotes first: a client that joins during boot waits on ReplicatedStorage.Remotes.
Net.setupServer()

DataService.init(PROFILE)
MonetizationService.init()
StateService.init()
WorldService.init()
YardService.init()
EventsService.init()
StoreService.init()

DataService.start()
MonetizationService.start()
StateService.start()
-- WorldService has no start(): the world is built in init and only changes on request after that.
YardService.start()
EventsService.start()
StoreService.start()
