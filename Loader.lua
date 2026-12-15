--[[
	Loader - NativeSoutherner_Cheat.lua

	RAW_URL sudah diisi dan sudah dicek: mengembalikan 200 dan hash-nya
	identik dengan file lokal. Cukup paste isi file INI ke executor.

	Jalur Xeno: join game dulu, tunggu map selesai loading, lalu paste isi
	file ini ke Xeno dan Execute. Menu dibuka dengan RightControl.

	Kalau nanti script utama diedit, upload ulang NativeSoutherner_Cheat.lua
	ke repo yang sama supaya loader menarik versi baru.

	Kalau tidak mau pakai loader: buka NativeSoutherner_Cheat.lua, copy semua
	isinya, paste ke executor, Execute.
--]]

local RAW_URL = "https://raw.githubusercontent.com/lutvi01/try-/refs/heads/main/NativeSoutherner_Cheat.lua"

-- matikan instance lama dulu supaya tidak dobel menu / dobel loop
local old = getgenv and getgenv().NS_CHEAT
if old and old.Destroy then
	pcall(old.Destroy)
end

-- Xeno punya request/game:HttpGet, tapi tidak selalu dua-duanya. Coba bergantian.
local function fetch()
	local attempts = {}

	if type(request) == "function" then
		table.insert(attempts, function()
			local res = request({ Url = RAW_URL, Method = "GET" })
			return res and res.Body
		end)
	end

	if type(game.HttpGet) == "function" then
		table.insert(attempts, function()
			return game:HttpGet(RAW_URL, true)
		end)
	end

	for _, attempt in ipairs(attempts) do
		local ok, body = pcall(attempt)
		if ok and type(body) == "string" and #body > 200 then
			return body
		end
	end

	return nil, "download gagal (request / game:HttpGet tidak tersedia)"
end

local source, fetchError = fetch()

if type(source) ~= "string" or #source < 200 then
	warn("[NS] " .. tostring(fetchError or "respons kosong"))
	return
end

if type(loadstring) ~= "function" then
	warn("[NS] executor ini tidak punya loadstring; pakai NativeSoutherner_Cheat.lua langsung")
	return
end

local chunk, parseError = loadstring(source)
if not chunk then
	warn("[NS] syntax error: " .. tostring(parseError))
	return
end

local ran, runtimeError = pcall(chunk)
if not ran then
	warn("[NS] runtime error: " .. tostring(runtimeError))
end