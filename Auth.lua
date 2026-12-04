print("[PunkX] release 2026-11-19t auth")
-- ==========================================
-- 🛡️ ANTI-DETECTION: SILENT CONSOLE
-- ==========================================
-- CHANGE: Added silent console to hide print statements from BAC
--local _original_print = print
--print = function(...) end -- All prints are now silent

-- Optional: Keep original for debugging
--if getgenv then
   -- getgenv()._debug_print = _original_print
--end
--_G._debug_print = _original_print
--_G._original_print = _original_print  -- ✅ ADD THIS LINE
--_G._original_warn = warn  -- ✅ ADD THIS LINE TOO
-- ==========================================

local KeySystem = {}

-- // CONFIGURATION //
local CONFIG = { 
    serviceId = "punkxreleasekey", -- Your service ID
    fileName = "Punk-X-Files/punk-x-key.txt",
    oldFileName = "punk-x-key.txt",
    autoSave = true,
    -- X-36: the previous webhook (1462092315190624330/...) 404s on every
    -- launch, and it fired from the game thread inside the key window.  Leave
    -- it empty by default; set CONFIG.discordWebhook (or env PUNKX_WEBHOOK) if
    -- a live endpoint is ever wanted again.
    discordWebhook = "" -- disabled: dead endpoint, was a per-launch failure
}

-- // API CONFIGURATION //
local API = {
    -- Panda moved the API: the old host answers 308 to this one.  Calling
    -- it directly removes the redirect hop entirely.
    baseURL = "https://api.pandauth.com/api/v1",
    keyPageURL = "https://new.pandadevelopment.net/getkey/"
}

-- ==========================================
-- 🛡️ ANTI-DETECTION: CLONEREF SERVICES
-- ==========================================
-- CHANGE: Added cloneref to protect service references from detection
local cloneref = cloneref or function(obj) return obj end

-- // SERVICES //
local HttpService = cloneref(game:GetService("HttpService"))
local RbxAnalytics = cloneref(game:GetService("RbxAnalyticsService"))
-- ==========================================

-- // SAFE REQUEST FUNCTION //
local httpRequest = (syn and syn.request) or (http and http.request) or request or http_request

-- // HELPER: Get HWID //
local function getHWID()
    if gethwid then 
        local success, hwid = pcall(gethwid)
        if success and hwid then
            return hwid
        end
    end
    -- Fallback to analytics client ID
    local clientId = tostring(RbxAnalytics:GetClientId())
    return clientId:gsub("-", "")
end

-- // DISCORD WEBHOOK NOTIFICATION //
local function SendDiscordNotification(eventType, keyData)
    if not CONFIG.discordWebhook or CONFIG.discordWebhook == "" then
        return -- Webhook not configured
    end
    
    -- Determine embed color and title based on event
    local embed_color = 3066993 -- Green by default
    local embed_title = "🔑 Key Activity"
    
    if eventType == "validated" then
        embed_color = 3066993 -- Green
        embed_title = "✅ Key Validated"
    elseif eventType == "generated" then
        embed_color = 3447003 -- Blue
        embed_title = "🔑 Key Generated"
    elseif eventType == "invalid" then
        embed_color = 15158332 -- Red
        embed_title = "❌ Invalid Key Attempt"
    end
    
    -- Build embed fields
    local fields = {}
    
    if keyData.key then
        table.insert(fields, {
            name = "Key",
            value = "`" .. keyData.key .. "`",
            inline = true
        })
    end
    
    if keyData.hwid then
        table.insert(fields, {
            name = "HWID",
            value = "`" .. keyData.hwid .. "`",
            inline = true
        })
    end
    
    if keyData.isPremium ~= nil then
        table.insert(fields, {
            name = "Type",
            value = keyData.isPremium and "💎 Premium" or "⭐ Free",
            inline = true
        })
    end
    
    if keyData.expireDate then
        table.insert(fields, {
            name = "Expires",
            value = keyData.expireDate,
            inline = false
        })
    end
    
    if keyData.message then
        table.insert(fields, {
            name = "Status",
            value = keyData.message,
            inline = false
        })
    end
    
    -- Add timestamp
    table.insert(fields, {
        name = "Timestamp",
        value = os.date("%B %d, %Y at %I:%M %p"),
        inline = false
    })
    
    -- Build webhook payload
    local data = {
        embeds = {{
            title = embed_title,
            color = embed_color,
            fields = fields,
            footer = {
                text = "Punk X Key System",
                icon_url = "https://cdn.discordapp.com/attachments/1462092249184600240/1465964218082918570/px_icon.png"
            }
        }}
    }
    
    -- Send webhook (wrapped in pcall to prevent errors from blocking execution)
    task.spawn(function()
        pcall(function()
            httpRequest({
                Url = CONFIG.discordWebhook,
                Method = "POST",
                Headers = {
                    ["Content-Type"] = "application/json"
                },
                Body = HttpService:JSONEncode(data)
            })
        end)
    end)
end

-- // FUNCTION 1: Generate Key URL //
function KeySystem.GetKeyURL()
    local hwid = getHWID()
    return API.keyPageURL .. CONFIG.serviceId .. "?hwid=" .. hwid
end

-- // FUNCTION 1B: Open Get Key (NEW FEATURE) //
function KeySystem.OpenGetKey()
    local url = KeySystem.GetKeyURL()
    if setclipboard then
        setclipboard(url)
       -- print("[AUTH] Key URL copied to clipboard!")
    end
    return url
end

-- // FUNCTION 2: Validate Key (WITH SILENT MODE TO PREVENT DUPLICATE WEBHOOKS) //
-- X-163: `requestFn` selects the transport.
--
-- The loader's startup check uses the blocking `httpRequest`, which is correct
-- there because it runs before the pump is servicing that thread.  The periodic
-- revalidation loop passes `request_wait`, the async variant, because by then
-- the pump is live.
--
-- X-181: New.lua does not call this on a normal launch - it reads the native
-- decision (__punk_key_decide: unlock=1, source=none = loader authority).  Its
-- fallback passes `request_wait` too, so no call site blocks on the script
-- thread.
--
-- FOURTH and optional, so the existing 1-, 2- and 3-argument call sites
-- (Main.lua, New.lua) are untouched.
function KeySystem.Validate(key, Premium_Verification, silent, requestFn)
    if not httpRequest then return false, "Executor missing HTTP" end
    
    -- 1. Clean Key
    if not key then return false, "No key provided" end
    key = key:gsub(" ", ""):gsub("\n", ""):gsub("\r", "")
    
    local hwid = getHWID()
    
    -- 2. Build Request Body
    local requestBody = {
        ServiceID = CONFIG.serviceId,
        HWID = hwid,
        Key = key
    }
    
    -- ==========================================
    -- 🛡️ ANTI-DETECTION: GENERIC USER-AGENT
    -- ==========================================
    -- 3. Send Request
    --
    -- device_measured: an auth decision was once taken from a 200 response whose
    -- request had NO Content-Type, and Panda answered
    --   {"Authenticated_Status":"Failed","Note":"ServiceID is required"}
    -- because it does not parse an untyped body at all.  That reads exactly like
    -- "the key was rejected" and cost hours.  So the decision logs status= and
    -- whether a content-type was actually sent: a malformed REQUEST must be
    -- distinguishable from a refused KEY in the log itself.
    local reqHeaders = {
        ["Content-Type"] = "application/json",
                -- A Windows token on Android is what WAF rules key on;
                -- a plain mobile browser UA is what the site serves normally.
        ["User-Agent"] = "Mozilla/5.0 (Linux; Android 16; Mobile) "
            .. "AppleWebKit/537.36 (KHTML, like Gecko) "
            .. "Chrome/131.0.0.0 Mobile Safari/537.36"
    }

    local sentContentType = type(reqHeaders["Content-Type"]) == "string"

    local transport = (type(requestFn) == "function") and requestFn or httpRequest

    local success, response = pcall(function()
        return transport({
            Url = API.baseURL .. "/keys/validate",
            Method = "POST",
            Headers = reqHeaders,
            Body = HttpService:JSONEncode(requestBody)
        })
    end)
    -- ==========================================
    
    if not success or not response then 
        -- Send webhook notification for connection error (only if not silent)
        if not silent then
            SendDiscordNotification("invalid", {
                key = key,
                hwid = hwid,
                message = "Connection Error"
            })
        end
        -- X-168: NO ANSWER (nil), not a refusal (false).
        --
        -- A transport failure used to return bare `false`, which every caller
        -- reads as "the server said invalid" - so a dropped connection deleted the
        -- record AND locked the session mid-game.  Three states are required:
        --   true  the server said valid
        --   false the server PARSED a refusal   -> lock
        --   nil   no answer at all              -> retry, never lock
        print("[auth] decision ok=nil status=0 content_type="
            .. (sentContentType and "1" or "0") .. " note=no-answer")
        return nil, "Connection Error"
    end
    
    -- X-168: a timeout is "no answer".  request_wait marks it NoAnswer precisely
    -- so this function does not have to infer it from StatusCode == 0, which is
    -- also what a successful HTTP 000 would look like.
    if type(response) == "table" and (response.NoAnswer or response.TimedOut) then
        print("[auth] decision ok=nil status=timeout content_type="
            .. (sentContentType and "1" or "0") .. " note=no-answer")
        return nil, "Connection Error"
    end

    -- 4. Decode JSON
    local data = nil
    local decodeSuccess = pcall(function() 
        data = HttpService:JSONDecode(response.Body) 
    end)
    
    if not decodeSuccess or not data then
        -- An unparseable body is also "no answer": the server replied, but not
        -- with a decision.  Locking on this would punish a captive portal or a
        -- proxy error page exactly like a revoked key.
        print("[auth] decision ok=nil status="
            .. tostring(response.StatusCode or "n/a")
            .. " content_type=" .. (sentContentType and "1" or "0")
            .. " note=unparseable")
        return nil, "Invalid JSON response"
    end
    
    -- X-193 (found during X-180 4b): an HTTP-level refusal is NOT a key
    -- refusal.  429 and 5xx carry no decision about the key.  device_measured:
    -- a 429 body {"success":false,"message":"Rate limit exceeded for key
    -- validation"} was parsed as valid=false, which deleted the record and
    -- locked the session.  Return "no answer" so the caller retries (X-170
    -- backoff) and never locks.
    local httpStatus = tonumber(response.StatusCode or response.Status or 0)
    if httpStatus == 429 or httpStatus >= 500 then
        print("[auth] decision ok=nil status=" .. tostring(httpStatus)
            .. " content_type=" .. (sentContentType and "1" or "0")
            .. " note=http-error")
        return nil, "HTTP " .. tostring(httpStatus)
    end

    -- 5. Check Authentication
    local isAuthenticated = data.Authenticated_Status == "Success"
    local isPremium = data.Key_Premium or false

    -- The rule: an auth decision must state status= and whether a content-type
    -- was sent, so a MALFORMED REQUEST cannot be read as a REJECTED KEY.  A
    -- server that refuses to parse the body still answers 200 with a rejection
    -- note, and without this line that is indistinguishable from a dead key.
    print("[auth] decision ok=" .. tostring(isAuthenticated)
        .. " status=" .. tostring(response.StatusCode or response.Status or "n/a")
        .. " content_type=" .. (sentContentType and "1" or "0")
        .. " note=" .. tostring(data.Note or "-"))

    -- X-198: the raw Note on a refusal, before any mapping.  A foreign key
    -- arrives as source=sync today and would be called "revoked"; the string
    -- Panda actually sends is not guessed here.
    if not isAuthenticated then
        print("[PunkX] key: refusal note=" .. tostring(data.Note or "-")
            .. " status=" .. tostring(response.StatusCode or response.Status or "n/a"))
    end

    -- X-192: the raw expiry, once, on the next key that has one.  Nobody has
    -- seen this field's format; it is null for a permanent key, so the value
    -- path has never run.  No behaviour change.
    if data.Expire_Date ~= nil then
        print("[PunkX] key: Expire_Date=" .. tostring(data.Expire_Date))
    end
    
    -- 6. Apply Premium Verification (if requested)
    local isValid = isAuthenticated
    local message = data.Note or (isAuthenticated and "Key validated!" or "Invalid key")
    
    if Premium_Verification and isAuthenticated and not isPremium then
        isValid = false
        message = "Premium key required"
    end
    
    -- 7. Send Discord Webhook Notification (ONLY IF NOT SILENT)
    if not silent then
        if isValid then
            -- Send success notification
            SendDiscordNotification("validated", {
                key = key,
                hwid = hwid,
                isPremium = isPremium,
                expireDate = data.Expire_Date,
                message = message
            })
        else
            -- Send failure notification
            SendDiscordNotification("invalid", {
                key = key,
                hwid = hwid,
                message = message
            })
        end
    end
    
    -- 8. Save Key (if valid and auto-save enabled)
    if isValid and CONFIG.autoSave and writefile then
        pcall(function()
            if isfolder and not isfolder("Punk-X-Files") then
                makefolder("Punk-X-Files")
            end
            writefile(CONFIG.fileName, key)
           -- print("[AUTH] ✅ Key saved to " .. CONFIG.fileName)
        end)
    end
    
    -- 9. Return Result
    return isValid, {
        message = message,
        isPremium = isPremium,
        expireDate = data.Expire_Date,
        rawData = data
    }
end

-- // FUNCTION 3: Auto Load with Migration (UNCHANGED) //
function KeySystem.GetSavedKey()
    if not (isfile and readfile) then return nil end
    
    -- STEP 1: Check OLD location for migration
    if isfile(CONFIG.oldFileName) then
        local success, content = pcall(function()
            return readfile(CONFIG.oldFileName)
        end)
        
        if success and content and #content > 1 then
            -- MIGRATE: Move to new location
            if writefile and delfile then
                pcall(function()
                    if isfolder and not isfolder("Punk-X-Files") then
                        makefolder("Punk-X-Files")
                      --  print("[AUTH] Created Punk-X-Files folder")
                    end
                    writefile(CONFIG.fileName, content)
                    delfile(CONFIG.oldFileName)
                  --  print("[AUTH] ✅ Migrated key to Punk-X-Files/")
                end)
            end
            return content
        end
    end
    
    -- STEP 2: Check NEW location
    if isfile(CONFIG.fileName) then
        local success, content = pcall(function()
            return readfile(CONFIG.fileName)
        end)
        if success and content and #content > 1 then
            return content
        end
    end
    
    return nil
end

return KeySystem
