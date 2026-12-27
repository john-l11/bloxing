--!strict

-- Turns Robux purchases of coin packs into coins.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Profiles = require(script.Parent:WaitForChild("Profiles"))

local Purchases = {}

function Purchases.start(notice: RemoteEvent)
	local coinsFor: { [number]: number } = {}
	for _, pack in Config.COIN_PACKS do
		if pack.productId ~= 0 then
			coinsFor[pack.productId] = pack.coins
		end
	end

	-- Roblox calls this after a purchase, and again when the player next joins if it wasn't granted.
	MarketplaceService.ProcessReceipt = function(receipt)
		local coins = coinsFor[receipt.ProductId]
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		if not coins then
			warn("[Bloxing] No coin pack in Config uses product " .. tostring(receipt.ProductId))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		elseif not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local stored, fresh = Profiles.grantPurchase(player, receipt.PurchaseId, coins)
		if player.Parent then
			if fresh then
				notice:FireClient(player, coins .. " coins added. Thank you!")
			elseif not stored then
				notice:FireClient(player, "Your coins are delayed. They'll be added when you rejoin.")
			end
		end
		return if stored
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

return Purchases
