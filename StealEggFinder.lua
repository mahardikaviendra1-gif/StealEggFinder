
--========================================================
-- STEAL AN EGG • PUBLIC SERVER AUTO HOP FINAL
-- Place ID: 107778070777162
-- Public servers only
-- Scanner: 700 servers
-- Lowest player priority
-- Real client ping verification
-- Automatic re-hop
--========================================================

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
local GEN = getgenv()

local PLACE_ID = 107778070777162
local TARGET = 700
local LIMIT = 100
local MAX_PLAYERS = 7
local MAX_HOPS = 8
local MAX_PING = 60
local REQUEST_DELAY = 2

local Request =
    (syn and syn.request)
    or (http and http.request)
    or http_request
    or request
    or (fluxus and fluxus.request)

local Queue = queue_on_teleport

if type(Request) ~= "function" then
    warn("HTTP request unavailable")
    return
end

if type(Queue) ~= "function" then
    warn("queue_on_teleport unavailable")
    return
end

--========================================================
-- PREVENT DUPLICATE RUN
--========================================================

local OLD = GEN.StealEggFinder

if OLD and OLD.searching then
    warn("Finder is already running")
    return
end

local STATE = {
    searching = true,
    candidates = {},
    tried = {},
    hopIndex = 1,
    hopCount = 0,
    finishedPing = nil,
    continuation = nil
}

GEN.StealEggFinder = STATE

--========================================================
-- CONTINUATION AFTER TELEPORT
--========================================================

local CONTINUATION = [=[
task.wait(8)

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")

local LP = Players.LocalPlayer
local GEN = getgenv()
local S = GEN.StealEggFinder

if not S or not S.searching then
    return
end

local samples = {}

for i = 1, 5 do
    local ok, value = pcall(function()
        return LP:GetNetworkPing() * 1000
    end)

    if ok and type(value) == "number" then
        table.insert(samples, value)
    end

    task.wait(0.7)
end

if #samples == 0 then
    S.searching = false
    warn("Ping measurement failed")
    return
end

table.sort(samples)

local ping = math.floor(
    samples[math.ceil(#samples / 2)] + 0.5
)

S.finishedPing = ping

print("REAL CLIENT PING:", ping, "ms")

-- ACCEPT

if ping <= 60 then
    S.searching = false
    print("ACCEPTED PUBLIC SERVER")
    print("FINAL PING:", ping, "ms")
    return
end

-- REJECT

S.hopCount = S.hopCount + 1

if S.hopCount >= 8 then
    S.searching = false
    warn("Maximum hop attempts reached")
    return
end

S.hopIndex = S.hopIndex + 1

local candidate = S.candidates[S.hopIndex]

if not candidate then
    S.searching = false
    warn("No more public servers")
    return
end

if S.tried[candidate.id] then
    S.searching = false
    warn("Candidate already tried")
    return
end

S.tried[candidate.id] = true

local q = queue_on_teleport

if type(q) ~= "function" then
    S.searching = false
    warn("Queue unavailable")
    return
end

-- Queue the SAME continuation before every hop

q(S.continuation)

print("AUTO HOP:", S.hopCount)
print("NEXT SERVER:", candidate.id)

TeleportService:TeleportToPlaceInstance(
    107778070777162,
    candidate.id,
    LP
)
]=]

STATE.continuation = CONTINUATION

--========================================================
-- SCAN PUBLIC SERVERS
--========================================================

local function scanServers()

    local results = {}
    local seen = {}
    local cursor = ""
    local scanned = 0
    local lastRequest = 0

    while scanned < TARGET do

        local elapsed = os.clock() - lastRequest

        if elapsed < REQUEST_DELAY then
            task.wait(REQUEST_DELAY - elapsed)
        end

        local url =
            "https://games.roblox.com/v1/games/"
            .. PLACE_ID
            .. "/servers/Public?sortOrder=Asc"
            .. "&excludeFullGames=true&limit="
            .. LIMIT

        if cursor ~= "" then
            url = url .. "&cursor="
                .. HttpService:UrlEncode(cursor)
        end

        lastRequest = os.clock()

        local response = nil

        for attempt = 1, 5 do

            local ok, result = pcall(function()
                return Request({
                    Url = url,
                    Method = "GET"
                })
            end)

            if ok and result then

                if result.StatusCode == 200 then
                    response = result
                    break

                elseif result.StatusCode == 429 then
                    task.wait(math.min(attempt * 5, 25))

                else
                    task.wait(math.min(attempt * 2, 10))
                end

            else
                task.wait(math.min(attempt * 2, 10))
            end
        end

        if not response then
            warn("Page request failed")
            break
        end

        local ok, data = pcall(function()
            return HttpService:JSONDecode(response.Body)
        end)

        if not ok or type(data) ~= "table" then
            warn("Invalid server response")
            break
        end

        for _, server in ipairs(data.data or {}) do

            if scanned >= TARGET then
                break
            end

            scanned = scanned + 1

            local id = server.id
            local count = tonumber(server.playing) or 999

            if id
            and not seen[id]
            and count < MAX_PLAYERS then

                seen[id] = true

                table.insert(results, {
                    id = id,
                    playing = count,
                    ping = tonumber(server.ping)
                })
            end
        end

        print(
            "SCANNED:",
            scanned,
            "/",
            TARGET,
            "FOUND:",
            #results
        )

        cursor = data.nextPageCursor or ""

        if cursor == "" then
            break
        end
    end

    return results
end

--========================================================
-- SORT CANDIDATES
--========================================================

print("SCANNING PUBLIC SERVERS...")

local candidates = scanServers()

if #candidates == 0 then
    STATE.searching = false
    warn("No suitable public servers found")
    return
end

table.sort(candidates, function(a, b)

    if a.playing ~= b.playing then
        return a.playing < b.playing
    end

    return (a.ping or 999) < (b.ping or 999)
end)

STATE.candidates = candidates

--========================================================
-- FIRST SERVER
--========================================================

local first = candidates[1]

STATE.tried[first.id] = true

print("SELECTED PUBLIC SERVER:", first.id)
print("PLAYER COUNT:", first.playing)

-- Queue verification for the first arrival

Queue(CONTINUATION)

TeleportService:TeleportToPlaceInstance(
    PLACE_ID,
    first.id,
    LP
)

