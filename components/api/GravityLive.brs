' ============================================================
' GravityLive.brs - adaptador Gravity (etapa 3): TV ao vivo e busca.
'
' Formatos confirmados no servidor:
'  GET /api/iptv/groups   -> {groups:[{group, channelCount, priority, showInHome, homeSectionLabel}]}
'  GET /api/iptv/channels -> {channels:[{id, name, group, logo, streamUrl, status, lowLatency}]}
'  GET /api/iptv/now-and-next?limit=80 -> {channels:[{id, ..., now, next}]} (now/next podem ser null)
'  Proxy: /api/iptv-proxy/proxy?url=<enc>&channelId=<id>&channelName=<enc>&userId=<id>
'         devolve a playlist HLS reescrita com caminhos /api/iptv-proxy/... (o player resolve)
'  POST /api/iptv-proxy/close-session {userId, channelId} -> {success:true}
' ============================================================

function Gravity_liveExecute(ctx as Object, op as String, params as Object) as Dynamic
    if op = "live.channels" then return Gravity_liveChannels(ctx)
    if op = "live.prepare" then return Gravity_livePrepare(ctx)
    if op = "live.guide" then return Gravity_liveGuide(ctx)
    if op = "live.close" then return Gravity_liveClose(ctx, params)
    if op = "search.all" then return Gravity_searchAll(ctx, params)
    return invalid
end function

' URL do proxy do Gravity para um canal (vazia se não houver usuário logado)
function Gravity_proxyUrl(ctx as Object, id as String, name as String, streamUrl as String) as String
    user = Storage_getUser()
    if user = invalid or streamUrl = "" then return ""
    return ctx.base + "/api/iptv-proxy/proxy?url=" + Utils_urlEncode(streamUrl) + "&channelId=" + Utils_urlEncode(id) + "&channelName=" + Utils_urlEncode(name) + "&userId=" + Utils_urlEncode(Utils_toStr(user.id))
end function

' params: {} -> { groups: [{id, name, count}], channels: [Channel] }
' Channel inclui proxyUrl (preferida) e streamUrl (reserva).
function Gravity_liveChannels(ctx as Object) as Object
    chRes = Gravity_rest(ctx, "GET", "/api/iptv/channels")
    if not chRes.ok then return ApiClient_fail(chRes.error)
    channels = []
    for each v in Gravity_listOf(chRes.data)
        ch = Gravity_mapChannel(ctx, v)
        if ch <> invalid
            ch.proxyUrl = Gravity_proxyUrl(ctx, ch.id, ch.title, ch.streamUrl)
            channels.Push(ch)
        end if
    end for

    ' Grupos ordenados por priority; grupos sem canal ativo ficam de fora
    counts = {}
    for each ch in channels
        if counts.DoesExist(ch.group)
            counts[ch.group] = counts[ch.group] + 1
        else
            counts[ch.group] = 1
        end if
    end for
    groups = []
    seen = {}
    gRes = Gravity_rest(ctx, "GET", "/api/iptv/groups")
    if gRes.ok
        for each g in Gravity_sortBy(Gravity_listOf(gRes.data), "priority")
            if Utils_isAA(g)
                name = Utils_toStr(Utils_first([g.group, g.name]))
                if name <> "" and counts.DoesExist(name) and not seen.DoesExist(name)
                    seen[name] = true
                    groups.Push({ id: name, name: name, count: counts[name] })
                end if
            end if
        end for
    end if
    ' Grupos presentes nos canais mas ausentes em /groups
    for each ch in channels
        if ch.group <> "" and not seen.DoesExist(ch.group)
            seen[ch.group] = true
            groups.Push({ id: ch.group, name: ch.group, count: counts[ch.group] })
        end if
    end for
    return ApiClient_ok({ groups: groups, channels: channels })
end function

' Dados para o player ao vivo: headers (cookie) + guia
function Gravity_livePrepare(ctx as Object) as Object
    headers = []
    cookie = Storage_getCookieHeader()
    if cookie <> "" then headers.Push("Cookie: " + cookie)
    guide = {}
    g = Gravity_liveGuide(ctx)
    if g.ok then guide = g.data.guide
    return ApiClient_ok({ headers: headers, guide: guide })
end function

' -> { guide: { <channelId>: { now: Program|invalid, next: Program|invalid } } }
' Program: { title, startText ("20:00"), endText ("21:00"), startSec, endSec }
' Canais sem programação simplesmente não aparecem no mapa.
function Gravity_liveGuide(ctx as Object) as Object
    r = Gravity_rest(ctx, "GET", "/api/iptv/now-and-next?limit=80")
    if not r.ok then return ApiClient_fail(r.error)
    guide = {}
    for each v in Gravity_listOf(r.data)
        if Utils_isAA(v)
            nowP = Gravity_mapProgram(v.now)
            nextP = Gravity_mapProgram(v["next"])
            if nowP <> invalid or nextP <> invalid then guide[Utils_toStr(v.id)] = { now: nowP, upcoming: nextP }
        end if
    end for
    return ApiClient_ok({ guide: guide })
end function

function Gravity_mapProgram(p as Dynamic) as Dynamic
    if not Utils_isAA(p) then return invalid
    title = Utils_toStr(Utils_first([p.title, p.name, p.programme, p.program]))
    if title = "" then return invalid
    startSec = Gravity_timeToSeconds(Utils_first([p.start, p.startTime, p.begin, p.startsAt]))
    endSec = Gravity_timeToSeconds(Utils_first([p.stop, p.end, p.endTime, p.endsAt]))
    return {
        title: title
        startText: Gravity_clockText(startSec)
        endText: Gravity_clockText(endSec)
        startSec: startSec
        endSec: endSec
    }
end function

' ISO 8601 ("2026-11-16T20:00:00.000Z"), segundos ou milissegundos -> segundos (0 = desconhecido)
function Gravity_timeToSeconds(v as Dynamic) as Integer
    if Utils_isNumber(v)
        n = v * 1.0
        if n > 100000000000 then n = n / 1000
        return Int(n)
    end if
    s = Utils_toStr(v).Trim()
    if s = "" then return 0
    if CreateObject("roRegex", "^[0-9]+$", "").IsMatch(s) then return Gravity_timeToSeconds(Val(s))
    ' remove milissegundos (".000") que alguns firmwares não aceitam
    s = CreateObject("roRegex", "\.[0-9]+", "").Replace(s, "")
    dt = CreateObject("roDateTime")
    dt.FromISO8601String(s)
    return dt.AsSeconds()
end function

function Gravity_clockText(seconds as Integer) as String
    if seconds <= 0 then return ""
    dt = CreateObject("roDateTime")
    dt.FromSeconds(seconds)
    dt.ToLocalTime()
    return Utils_pad2(dt.GetHours()) + ":" + Utils_pad2(dt.GetMinutes())
end function

' params: { channelId }
function Gravity_liveClose(ctx as Object, params as Object) as Object
    user = Storage_getUser()
    if user = invalid then return ApiClient_ok({})
    body = Gravity_input(["userId", Utils_toInt(user.id), "channelId", Utils_toInt(params.channelId)])
    r = Gravity_rest(ctx, "POST", "/api/iptv-proxy/close-session", body)
    if not r.ok then return ApiClient_fail(r.error)
    return ApiClient_ok({})
end function

' ---------- Busca ----------

' params: { query } -> { query, movies, series, novelas }  (um único lote tRPC)
function Gravity_searchAll(ctx as Object, params as Object) as Object
    q = Utils_toStr(params.query).Trim()
    if Len(q) < 2 then return ApiClient_ok({ query: q, movies: [], series: [], novelas: [] })
    r = Gravity_trpcQuery(ctx, [
        { proc: "videos.list", input: Gravity_input(["search", q, "limit", 30, "offset", 0, "mediaType", "movie"]) }
        { proc: "videos.listSeries", input: Gravity_input(["search", q, "limit", 30, "offset", 0, "mediaType", "series"]) }
        { proc: "videos.listSeries", input: Gravity_input(["search", q, "limit", 30, "offset", 0, "mediaType", "novela"]) }
    ])
    if not r.ok then return ApiClient_fail(r.error)
    for each e in r.results
        if not e.ok and e.error.code = "auth" then return e
    end for
    out = { query: q, movies: [], series: [], novelas: [] }
    if r.results[0].ok then out.movies = Gravity_mapList(ctx, Gravity_listOf(r.results[0].data), "movie")
    if r.results[1].ok then out.series = Gravity_mapList(ctx, Gravity_listOf(r.results[1].data), "series")
    if r.results[2].ok then out.novelas = Gravity_mapList(ctx, Gravity_listOf(r.results[2].data), "novela")
    return ApiClient_ok(out)
end function
