' ============================================================
' GravityAdapter.brs - adaptador do servidor "Gravity".
'
' TODO o conhecimento de endpoints, formato tRPC/REST e nomes de campos
' do Gravity fica aqui. As telas só recebem os modelos internos descritos
' em ApiClient.brs. Executa SEMPRE dentro de um Task.
'
' tRPC consulta : GET  /api/trpc/a,b?batch=1&input={"0":{"json":..},"1":..}
' tRPC mutation : POST /api/trpc/proc?batch=1  corpo {"0":{"json":{..}}}
' Sem entrada   : {"json":null,"meta":{"values":["undefined"]}}
' Resposta      : [ {result:{data:{json:..}}} | {error:{json:{message,data:{httpStatus,code}}}} ]
' Campos opcionais são OMITIDOS (null gera erro 400).
' ============================================================

function Gravity_execute(op as String, params as Object) as Object
    if op = "server.probe" then return Gravity_probe(params)

    base = Storage_getServer()
    if base = "" then return ApiClient_error("no_server", "Nenhum servidor configurado.")
    ctx = { base: base }

    if op = "auth.me" then return Gravity_authMe(ctx)
    if op = "auth.login" then return Gravity_login(ctx, params)
    if op = "auth.logout" then return Gravity_logout(ctx)
    if op = "home.featured" then return Gravity_featured(ctx)
    if op = "home.sections" then return Gravity_homeSections(ctx)
    if op = "catalog.movies" then return Gravity_movies(ctx, params)
    if op = "catalog.series" then return Gravity_series(ctx, params)
    if op = "catalog.categories" then return Gravity_categories(ctx)
    if op = "progress.continueWatching" then return Gravity_continueWatching(ctx, params)
    if op = "progress.batch" then return Gravity_progressBatch(ctx, params)
    ' Etapa 2 (GravityPlayback.brs)
    if op = "details.movie" then return Gravity_movieDetails(ctx, params)
    if op = "details.series" then return Gravity_seriesDetails(ctx, params)
    if op = "details.season" then return Gravity_seasonEpisodes(ctx, params)
    if op = "playback.prepare" then return Gravity_playbackPrepare(ctx, params)
    if op = "playback.nextEpisode" then return Gravity_nextEpisode(ctx, params)
    if op = "playback.saveProgress" then return Gravity_saveProgress(ctx, params)
    if op = "playback.markCompleted" then return Gravity_markCompleted(ctx, params)
    if op = "playback.ping" then return Gravity_playbackPing(ctx, params)
    if op = "playback.stop" then return Gravity_playbackStop(ctx, params)
    ' Etapa 3 (GravityLive.brs): live.* e search.*
    live = Gravity_liveExecute(ctx, op, params)
    if live <> invalid then return live
    return ApiClient_error("unsupported", "Operação não suportada: " + op)
end function

' ============================================================
' Transporte tRPC / REST
' ============================================================

' Cria um objeto JSON preservando a caixa das chaves (camelCase) e
' OMITINDO valores invalid. pairs = ["limit", 30, "mediaType", "movie"]
function Gravity_input(pairs as Object) as Object
    o = CreateObject("roAssociativeArray")
    i = 0
    while i + 1 < pairs.Count()
        if Utils_isValid(pairs[i + 1]) then o.AddReplace(pairs[i], pairs[i + 1])
        i = i + 2
    end while
    return o
end function

function Gravity_noInput() as Object
    o = CreateObject("roAssociativeArray")
    o.AddReplace("json", invalid)
    o.AddReplace("meta", { values: ["undefined"] })
    return o
end function

function Gravity_wrap(value as Dynamic) as Object
    o = CreateObject("roAssociativeArray")
    o.AddReplace("json", value)
    return o
end function

' calls: [ { proc: "videos.list", input: <qualquer valor> }, { proc: "auth.me" } ]
' (sem a chave "input" = procedimento sem entrada)
' Retorno: { ok, results: [ {ok, data, error} ], error }
function Gravity_trpcQuery(ctx as Object, calls as Object) as Object
    procs = []
    input = CreateObject("roAssociativeArray")
    for i = 0 to calls.Count() - 1
        c = calls[i]
        procs.Push(c.proc)
        if c.DoesExist("input")
            input.AddReplace(i.ToStr(), Gravity_wrap(c.input))
        else
            input.AddReplace(i.ToStr(), Gravity_noInput())
        end if
    end for
    url = ctx.base + "/api/trpc/" + procs.Join(",") + "?batch=1&input=" + Utils_urlEncode(FormatJson(input))
    res = Http_request("GET", url)
    return Gravity_parseTrpc(res, calls.Count())
end function

' Retorno: { ok, data, error }
function Gravity_trpcMutation(ctx as Object, proc as String, input as Dynamic, hasInput = true as Boolean) as Object
    payload = CreateObject("roAssociativeArray")
    if hasInput
        payload.AddReplace("0", Gravity_wrap(input))
    else
        payload.AddReplace("0", Gravity_noInput())
    end if
    res = Http_request("POST", ctx.base + "/api/trpc/" + proc + "?batch=1", payload)
    parsed = Gravity_parseTrpc(res, 1)
    if not parsed.ok then return ApiClient_fail(parsed.error)
    return parsed.results[0]
end function

function Gravity_parseTrpc(res as Object, count as Integer) as Object
    out = { ok: false, results: [], error: invalid }
    if res.error <> ""
        out.error = Gravity_httpError(res)
        return out
    end if
    arr = res.json
    if Utils_isAA(arr) and (Utils_isAA(arr.error) or Utils_isAA(arr.result)) then arr = [arr]
    if not Utils_isArray(arr)
        out.error = Gravity_httpError(res)
        if out.error.code = "server" and res.status >= 200 and res.status < 300
            out.error = ApiClient_errorObj("bad_response", "Resposta inesperada do servidor.", res.status)
        end if
        return out
    end if
    for i = 0 to count - 1
        out.results.Push(Gravity_trpcEntry(arr[i]))
    end for
    out.ok = true
    return out
end function

function Gravity_trpcEntry(entry as Dynamic) as Object
    if not Utils_isAA(entry) then return ApiClient_error("bad_response", "Resposta incompleta do servidor.")
    if Utils_isAA(entry.result)
        data = invalid
        if Utils_isAA(entry.result.data) then data = entry.result.data.json
        return ApiClient_ok(data)
    end if
    if Utils_isAA(entry.error)
        ej = entry.error.json
        if not Utils_isAA(ej) then ej = entry.error
        status = 0
        code = ""
        if Utils_isAA(ej.data)
            status = Utils_toInt(ej.data.httpStatus)
            code = Utils_toStr(ej.data.code)
        end if
        return ApiClient_fail(Gravity_errorFor(status, code, Utils_toStr(ej.message)))
    end if
    return ApiClient_error("bad_response", "Resposta inesperada do servidor.")
end function

' REST: { ok, data, error, status }
function Gravity_rest(ctx as Object, method as String, path as String, body = invalid as Dynamic) as Object
    res = Http_request(method, ctx.base + path, body)
    if res.error <> "" then return { ok: false, data: invalid, error: Gravity_httpError(res), status: 0 }
    if res.ok then return { ok: true, data: res.json, error: invalid, status: res.status }
    return { ok: false, data: res.json, error: Gravity_httpError(res), status: res.status }
end function

function Gravity_httpError(res as Object) as Object
    if res.error = "timeout" then return ApiClient_errorObj("timeout", "O servidor demorou demais para responder.")
    if res.error = "network" then return ApiClient_errorObj("offline", "Não foi possível conectar ao servidor. Verifique a rede e se o servidor está ligado.")
    msg = ""
    code = ""
    if Utils_isAA(res.json)
        msg = Utils_toStr(Utils_first([res.json.message, res.json.error]))
        code = Utils_toStr(res.json.error)
    end if
    if code = "not_authenticated" then return ApiClient_errorObj("auth", "Sua sessão expirou. Entre novamente.", res.status)
    return Gravity_errorFor(res.status, code, msg)
end function

function Gravity_errorFor(status as Integer, code as String, msg as String) as Object
    c = "server"
    ' O Gravity responde mutations sem sessão com 500 + "Not authenticated"
    lowerMsg = LCase(msg)
    notAuth = (lowerMsg = "not authenticated" or lowerMsg = "not_authenticated" or Instr(1, lowerMsg, "please login") > 0)
    if status = 401 or code = "UNAUTHORIZED" or code = "not_authenticated" or notAuth
        if notAuth then msg = ""
        c = "auth"
        if msg = "" or msg = "not_authenticated" or msg = "UNAUTHORIZED" then msg = "Sua sessão expirou. Entre novamente."
    else if status = 403 or code = "FORBIDDEN"
        c = "forbidden"
        if msg = "" then msg = "Acesso negado."
    else if status = 404 or code = "NOT_FOUND"
        c = "not_found"
        if msg = "" then msg = "Conteúdo não encontrado."
    else if status = 400 or code = "BAD_REQUEST"
        c = "bad_request"
        if msg = "" then msg = "Requisição inválida."
    else if msg = ""
        msg = "Erro no servidor"
        if status > 0 then msg = msg + " (HTTP " + status.ToStr() + ")"
        msg = msg + "."
    end if
    return ApiClient_errorObj(c, msg, status)
end function

' ============================================================
' Servidor e autenticação
' ============================================================

function Gravity_probe(params as Object) as Object
    url = Utils_toStr(params.url)
    if url = "" then return ApiClient_error("invalid_url", "Endereço inválido.")
    input = CreateObject("roAssociativeArray")
    input.AddReplace("0", Gravity_noInput())
    full = url + "/api/trpc/auth.me?batch=1&input=" + Utils_urlEncode(FormatJson(input))
    res = Http_request("GET", full, invalid, { noCookie: true, captureCookies: false })
    if res.error = "timeout" then return ApiClient_error("offline", "O servidor " + url + " não respondeu em 15 segundos. Verifique o endereço e se ele está ligado.")
    if res.error <> "" then return ApiClient_error("offline", "Não foi possível conectar a " + url + ". Verifique o endereço, a porta e se o servidor está ligado.")
    arr = res.json
    if Utils_isArray(arr) and arr.Count() > 0 and Utils_isAA(arr[0])
        if Utils_isAA(arr[0].result) or Utils_isAA(arr[0].error)
            return ApiClient_ok({ serverType: "gravity", url: url })
        end if
    end if
    return ApiClient_error("not_gravity", "O endereço respondeu (HTTP " + res.status.ToStr() + "), mas não parece ser um servidor Gravity.")
end function

function Gravity_mapUser(d as Dynamic) as Dynamic
    if not Utils_isAA(d) then return invalid
    id = Utils_toStr(d.id)
    if id = "" then return invalid
    name = Utils_toStr(Utils_first([d.name, d.displayName, d.username]))
    ' Somente id e name são guardados; os demais campos são ignorados.
    return { id: id, name: name }
end function

function Gravity_authMe(ctx as Object) as Object
    r = Gravity_trpcQuery(ctx, [{ proc: "auth.me" }])
    if not r.ok then return ApiClient_fail(r.error)
    e = r.results[0]
    if not e.ok
        if e.error.code = "auth" then return ApiClient_ok({ user: invalid })
        return e
    end if
    return ApiClient_ok({ user: Gravity_mapUser(e.data) })
end function

function Gravity_login(ctx as Object, params as Object) as Object
    ' Nova sessão: descarta cookies antigos
    Storage_setCookies([])
    body = Gravity_input(["username", Utils_toStr(params.username), "password", Utils_toStr(params.password)])
    r = Gravity_rest(ctx, "POST", "/api/auth/login", body)
    if not r.ok
        err = r.error
        serverMsg = ""
        if Utils_isAA(r.data) then serverMsg = Utils_toStr(Utils_first([r.data.error, r.data.message]))
        if r.status = 403
            err = ApiClient_errorObj("forbidden", "Usuário suspenso. Fale com o administrador do servidor.", 403)
            if serverMsg <> "" then err.message = serverMsg
        else if r.status = 401 or r.status = 400
            err = ApiClient_errorObj("auth", "Usuário ou senha incorretos.", r.status)
            if serverMsg <> "" and serverMsg <> "not_authenticated" then err.message = serverMsg
        end if
        return ApiClient_fail(err)
    end if
    me = Gravity_authMe(ctx)
    if not me.ok then return me
    if me.data.user = invalid then return ApiClient_error("auth", "O login foi aceito, mas o servidor não manteve a sessão (nenhum cookie recebido).")
    return me
end function

function Gravity_logout(ctx as Object) as Object
    Gravity_trpcMutation(ctx, "auth.logout", invalid, false)
    Storage_clearSession()
    return ApiClient_ok({})
end function

' ============================================================
' Mapeamento de modelos
' ============================================================

function Gravity_img(ctx as Object, path as Dynamic) as String
    return Utils_joinUrl(ctx.base, path)
end function

function Gravity_normKind(v as Dynamic) as String
    s = LCase(Utils_toStr(v))
    if s = "movie" or s = "filme" then return "movie"
    if s = "series" or s = "serie" or s = "tv" or s = "show" then return "series"
    if s = "novela" then return "novela"
    if s = "episode" then return "episode"
    return ""
end function

function Gravity_resolution(v as Dynamic) as String
    s = Utils_toStr(v).Trim()
    u = UCase(s)
    if u = "" then return ""
    if u = "2160P" or u = "4K" or u = "UHD" then return "4K"
    if u = "1440P" then return "2K"
    if u = "1080P" or u = "FHD" then return "1080p"
    if u = "720P" or u = "HD" then return "720p"
    return s
end function

function Gravity_mapMedia(ctx as Object, v as Dynamic, defaultKind as String) as Dynamic
    if not Utils_isAA(v) then return invalid
    id = Utils_toStr(v.id)
    if id = "" then return invalid
    kind = Gravity_normKind(Utils_first([v.mediaTypeResolved, v.mediaType]))
    if kind = "" then kind = defaultKind
    if kind = "" then kind = "movie"
    ' Episódios: o Gravity devolve mediaType "series"/"novela" + seriesId
    seriesKind = ""
    seriesId = ""
    if Utils_isValid(v.seriesId) and (Utils_isValid(v.episodeNumber) or kind = "episode")
        seriesId = Utils_toStr(v.seriesId)
        seriesKind = kind
        if seriesKind <> "novela" then seriesKind = "series"
        kind = "episode"
    end if
    categoryName = ""
    if Utils_isAA(v.category) then categoryName = Utils_toStr(v.category.name)

    year = Utils_toStr(Utils_first([v.year, v.releaseYear]))
    if year = ""
        d = Utils_toStr(Utils_first([v.releaseDate, v.firstAirDate]))
        if Len(d) >= 4 then year = Left(d, 4)
    end if
    if year = "0" then year = ""

    return {
        id: id
        kind: kind
        title: Utils_toStr(Utils_first([v.title, v.name, v.seriesTitle, v.originalTitle]))
        originalTitle: Utils_toStr(v.originalTitle)
        year: year
        rating: Utils_formatRating(v.rating)
        posterUrl: Gravity_img(ctx, v.posterUrl)
        backdropUrl: Gravity_img(ctx, v.backdropUrl)
        thumbUrl: Gravity_img(ctx, Utils_first([v.episodeThumbnailUrl, v.thumbnailUrl]))
        overview: Utils_toStr(Utils_first([v.overview, v.description, v.synopsis, v.plot]))
        resolution: Gravity_resolution(v.resolution)
        episodeCount: Utils_toInt(v.episodeCount)
        durationSec: Utils_toInt(v.duration)
        runtimeMin: Utils_toInt(v.runtime)
        categoryId: v.categoryId
        categoryName: categoryName
        seriesId: seriesId
        seriesKind: seriesKind
        season: Utils_toInt(v.seasonNumber)
        episode: Utils_toInt(v.episodeNumber)
        progress: 0.0
    }
end function

function Gravity_mapChannel(ctx as Object, v as Dynamic) as Dynamic
    if not Utils_isAA(v) then return invalid
    id = Utils_toStr(v.id)
    if id = "" then return invalid
    status = LCase(Utils_toStr(v.status))
    if status <> "" and status <> "active" then return invalid
    return {
        id: id
        kind: "channel"
        title: Utils_toStr(v.name)
        logoUrl: Gravity_img(ctx, v.logo)
        streamUrl: Utils_toStr(v.streamUrl)
        group: Utils_toStr(v.group)
        lowLatency: Utils_isTrue(v.lowLatency)
    }
end function

' Extrai a lista de uma resposta (array direto ou {items|results|...})
function Gravity_listOf(data as Dynamic) as Object
    if Utils_isArray(data) then return data
    if Utils_isAA(data)
        for each key in ["items", "results", "data", "videos", "series", "channels", "groups", "categories"]
            if Utils_isArray(data[key]) then return data[key]
        end for
    end if
    return []
end function

function Gravity_mapList(ctx as Object, list as Object, defaultKind as String) as Object
    items = []
    for each v in list
        item = Gravity_mapMedia(ctx, v, defaultKind)
        if item <> invalid then items.Push(item)
    end for
    return items
end function

' Ordenação estável (inserção) por um campo numérico
function Gravity_sortBy(list as Object, field as String) as Object
    out = []
    for each v in list
        if Utils_isAA(v)
            sortKey = Utils_toFloat(v[field])
            insertAt = out.Count()
            for i = 0 to out.Count() - 1
                if sortKey < Utils_toFloat(out[i][field])
                    insertAt = i
                    exit for
                end if
            end for
            tmp = []
            for i = 0 to out.Count() - 1
                if i = insertAt then tmp.Push(v)
                tmp.Push(out[i])
            end for
            if insertAt = out.Count() then tmp.Push(v)
            out = tmp
        end if
    end for
    return out
end function

function Gravity_pageResult(ctx as Object, r as Object, defaultKind as String, limit as Integer, offset as Integer) as Object
    if not r.ok then return ApiClient_fail(r.error)
    e = r.results[0]
    if not e.ok then return e
    raw = Gravity_listOf(e.data)
    items = Gravity_mapList(ctx, raw, defaultKind)
    return ApiClient_ok({ items: items, hasMore: raw.Count() >= limit, nextOffset: offset + raw.Count() })
end function

' ============================================================
' Home
' ============================================================

function Gravity_featured(ctx as Object) as Object
    r = Gravity_rest(ctx, "GET", "/api/trending/mixed")
    if not r.ok then return ApiClient_fail(r.error)
    return ApiClient_ok({ items: Gravity_mapList(ctx, Gravity_listOf(r.data), "movie") })
end function

sub Gravity_pushSection(sections as Object, id as String, title as String, rowType as String, items as Object)
    if items.Count() > 0 then sections.Push({ id: id, title: title, rowType: rowType, items: items, lazy: invalid })
end sub

function Gravity_homeSections(ctx as Object) as Object
    ' Um único lote tRPC para categorias e fileiras fixas
    r = Gravity_trpcQuery(ctx, [
        { proc: "categories.list" }
        { proc: "videos.list", input: Gravity_input(["limit", 30, "offset", 0, "mediaType", "movie"]) }
        { proc: "videos.listSeries", input: Gravity_input(["limit", 20, "offset", 0, "mediaType", "series"]) }
        { proc: "videos.listSeries", input: Gravity_input(["limit", 20, "offset", 0, "mediaType", "novela"]) }
    ])
    if not r.ok then return ApiClient_fail(r.error)
    for each e in r.results
        if not e.ok and e.error.code = "auth" then return e
    end for

    sections = []
    if r.results[1].ok then Gravity_pushSection(sections, "recent", "Adicionados Recentemente", "poster", Gravity_mapList(ctx, Gravity_listOf(r.results[1].data), "movie"))

    for each s in Gravity_liveHomeSections(ctx)
        sections.Push(s)
    end for

    trending = Gravity_rest(ctx, "GET", "/api/trending/series")
    if trending.ok then Gravity_pushSection(sections, "trending_series", "Séries em alta", "poster", Gravity_mapList(ctx, Gravity_listOf(trending.data), "series"))

    if r.results[2].ok then Gravity_pushSection(sections, "series", "Séries", "poster", Gravity_mapList(ctx, Gravity_listOf(r.results[2].data), "series"))
    if r.results[3].ok then Gravity_pushSection(sections, "novelas", "Novelas", "poster", Gravity_mapList(ctx, Gravity_listOf(r.results[3].data), "novela"))

    ' Uma fileira por categoria, carregada sob demanda (lazy)
    if r.results[0].ok
        for each c in Gravity_sortBy(Gravity_listOf(r.results[0].data), "displayOrder")
            skip = false
            if Utils_isNumber(c.videoCount) and c.videoCount = 0 then skip = true
            if Utils_isBool(c.isActive) and c.isActive = false then skip = true
            if not skip and Utils_isValid(c.id)
                sections.Push({
                    id: "cat_" + Utils_toStr(c.id)
                    title: Utils_toStr(c.name)
                    rowType: "poster"
                    items: invalid
                    lazy: { op: "catalog.movies", params: { categoryId: c.id, limit: 20, offset: 0 } }
                })
            end if
        end for
    end if

    return ApiClient_ok({ sections: sections })
end function

' Fileiras de canais na home (somente se tvLivePanel.enabled = true)
function Gravity_liveHomeSections(ctx as Object) as Object
    out = []
    s = Gravity_rest(ctx, "GET", "/api/app-settings/home")
    if not s.ok or not Utils_isAA(s.data) then return out
    panel = s.data.tvLivePanel
    if not Utils_isAA(panel) and Utils_isAA(s.data.settings) then panel = s.data.settings.tvLivePanel
    if not Utils_isAA(panel) then return out
    if not Utils_isTrue(panel.enabled) then return out

    chRes = Gravity_rest(ctx, "GET", "/api/iptv/channels")
    if not chRes.ok then return out
    channels = []
    for each v in Gravity_listOf(chRes.data)
        ch = Gravity_mapChannel(ctx, v)
        if ch <> invalid
            ch.proxyUrl = Gravity_proxyUrl(ctx, ch.id, ch.title, ch.streamUrl)
            channels.Push(ch)
        end if
    end for
    if channels.Count() = 0 then return out

    groups = []
    gRes = Gravity_rest(ctx, "GET", "/api/iptv/groups")
    if gRes.ok then groups = Gravity_sortBy(Gravity_listOf(gRes.data), "priority")

    ' Grupos marcados com showInHome (no grupo ou na lista do painel)
    panelGroups = {}
    if Utils_isArray(panel.groups)
        for each pg in panel.groups
            if Utils_isString(pg)
                panelGroups[pg] = true
            else if Utils_isAA(pg) and Utils_isTrue(pg.showInHome)
                panelGroups[Utils_toStr(Utils_first([pg.name, pg.id]))] = true
            end if
        end for
    end if
    ' Formato real: {groups:[{group, channelCount, priority, showInHome, homeSectionLabel}]}
    homeGroups = []
    for each g in groups
        if Utils_isAA(g)
            gName = Utils_toStr(Utils_first([g.group, g.name]))
            gId = Utils_toStr(g.id)
            if gName <> "" and (Utils_isTrue(g.showInHome) or panelGroups.DoesExist(gName) or (gId <> "" and panelGroups.DoesExist(gId)))
                label = Utils_toStr(g.homeSectionLabel)
                if label = "" then label = "TV Ao Vivo • " + gName
                homeGroups.Push({ id: gId, name: gName, label: label })
            end if
        end if
    end for

    if homeGroups.Count() = 0
        items = []
        for each ch in channels
            if items.Count() < 30 then items.Push(ch)
        end for
        Gravity_pushSection(out, "live_all", "TV Ao Vivo", "channel", items)
        return out
    end if

    for each g in homeGroups
        items = []
        for each ch in channels
            if items.Count() < 40 and (ch.group = g.name or (g.id <> "" and ch.group = g.id)) then items.Push(ch)
        end for
        Gravity_pushSection(out, "live_" + g.name, g.label, "channel", items)
    end for
    return out
end function

' ============================================================
' Catálogo
' ============================================================

function Gravity_movies(ctx as Object, params as Object) as Object
    limit = Utils_toInt(params.limit)
    if limit <= 0 then limit = 30
    offset = Utils_toInt(params.offset)
    search = invalid
    if Utils_isString(params.search) and params.search.Trim() <> "" then search = params.search.Trim()
    categoryId = invalid
    if Utils_isNumber(params.categoryId)
        categoryId = Int(params.categoryId)
    else if Utils_isString(params.categoryId) and params.categoryId <> ""
        categoryId = Utils_toInt(params.categoryId)
    end if
    input = Gravity_input(["limit", limit, "offset", offset, "mediaType", "movie", "categoryId", categoryId, "search", search])
    r = Gravity_trpcQuery(ctx, [{ proc: "videos.list", input: input }])
    return Gravity_pageResult(ctx, r, "movie", limit, offset)
end function

function Gravity_series(ctx as Object, params as Object) as Object
    limit = Utils_toInt(params.limit)
    if limit <= 0 then limit = 30
    offset = Utils_toInt(params.offset)
    kind = Utils_toStr(params.kind)
    if kind <> "novela" then kind = "series"
    search = invalid
    if Utils_isString(params.search) and params.search.Trim() <> "" then search = params.search.Trim()
    input = Gravity_input(["limit", limit, "offset", offset, "mediaType", kind, "search", search])
    r = Gravity_trpcQuery(ctx, [{ proc: "videos.listSeries", input: input }])
    return Gravity_pageResult(ctx, r, kind, limit, offset)
end function

function Gravity_categories(ctx as Object) as Object
    r = Gravity_trpcQuery(ctx, [{ proc: "categories.list" }])
    if not r.ok then return ApiClient_fail(r.error)
    e = r.results[0]
    if not e.ok then return e
    cats = []
    for each c in Gravity_sortBy(Gravity_listOf(e.data), "displayOrder")
        if Utils_isValid(c.id) then cats.Push({ id: c.id, name: Utils_toStr(c.name) })
    end for
    return ApiClient_ok({ categories: cats })
end function

' ============================================================
' Progresso / Continuar assistindo
' ============================================================

function Gravity_mapProgress(rec as Dynamic) as Dynamic
    if not Utils_isAA(rec) then return invalid
    posSec = Utils_toInt(Utils_first([rec.currentTime, rec.position]))
    dur = Utils_toInt(Utils_first([rec.totalDuration, rec.duration]))
    completed = Utils_isTrue(Utils_first([rec.completed, rec.isCompleted]))
    fraction = 0.0
    if dur > 0 then fraction = posSec / dur
    if fraction > 1 then fraction = 1.0
    if fraction >= 0.9 then completed = true
    ' Formato real: {currentTime, totalDuration, completed: 0|1, lastWatchedAt, watchedAt}
    updatedAt = Utils_toStr(Utils_first([rec.lastWatchedAt, rec.updatedAt, rec.watchedAt]))
    return { position: posSec, duration: dur, fraction: fraction, completed: completed, updatedAt: updatedAt }
end function

function Gravity_progressBatch(ctx as Object, params as Object) as Object
    ids = []
    if Utils_isArray(params.ids)
        for each id in params.ids
            n = Utils_toInt(id)
            if n > 0 then ids.Push(n)
        end for
    end if
    if ids.Count() = 0 then return ApiClient_ok({ progress: {} })
    r = Gravity_trpcQuery(ctx, [{ proc: "watchProgress.getBatchProgress", input: Gravity_input(["videoIds", ids]) }])
    if not r.ok then return ApiClient_fail(r.error)
    e = r.results[0]
    if not e.ok then return e
    out = {}
    if Utils_isAA(e.data)
        for each key in e.data
            p = Gravity_mapProgress(e.data[key])
            if p <> invalid then out[Utils_toStr(key)] = p
        end for
    end if
    return ApiClient_ok({ progress: out })
end function

' Ordem de preferência:
'  1) watchProgress.listInProgress (endpoint sugerido, ver docs/)
'  2) videos.getWatchHistory (histórico do servidor: vale para todos os aparelhos)
'  3) histórico local da Roku (params.entries) + getBatchProgress
function Gravity_continueWatching(ctx as Object, params as Object) as Object
    if Storage_read("cap_listInProgress") <> "0"
        r = Gravity_trpcQuery(ctx, [{ proc: "watchProgress.listInProgress", input: Gravity_input(["limit", 20]) }])
        if r.ok and r.results[0].ok
            items = []
            for each rec in Gravity_listOf(r.results[0].data)
                item = Gravity_mapServerProgressItem(ctx, rec)
                if item <> invalid then items.Push(item)
            end for
            return ApiClient_ok({ items: items, source: "server" })
        end if
        if r.ok and r.results[0].error.code = "not_found" then Storage_write("cap_listInProgress", "0")
        if r.ok and r.results[0].error.code = "auth" then return r.results[0]
    end if

    fromHistory = Gravity_continueFromHistory(ctx)
    if fromHistory <> invalid then return fromHistory

    entries = params.entries
    if not Utils_isArray(entries) or entries.Count() = 0 then return ApiClient_ok({ items: [], source: "local" })
    ids = []
    for each e in entries
        if Utils_isAA(e) then ids.Push(Utils_toStr(e.id))
    end for
    pr = Gravity_progressBatch(ctx, { ids: ids })
    if not pr.ok then return pr
    progress = pr.data.progress
    items = []
    for each e in entries
        if Utils_isAA(e)
            p = progress[Utils_toStr(e.id)]
            if p <> invalid and not p.completed and p.position > 10
                items.Push({
                    id: Utils_toStr(e.id)
                    kind: Utils_toStr(e.kind)
                    title: Utils_toStr(e.title)
                    subtitle: Utils_toStr(e.subtitle)
                    seriesId: Utils_toStr(e.seriesId)
                    season: Utils_toInt(e.season)
                    episode: Utils_toInt(e.episode)
                    posterUrl: Utils_toStr(e.poster)
                    backdropUrl: ""
                    thumbUrl: ""
                    overview: ""
                    year: ""
                    rating: ""
                    resolution: ""
                    episodeCount: 0
                    progress: p.fraction
                    position: p.position
                    duration: p.duration
                })
            end if
        end if
    end for
    return ApiClient_ok({ items: items, source: "local" })
end function

' Formato sugerido para watchProgress.listInProgress (ver README):
' [{ videoId, currentTime, totalDuration, updatedAt,
'    video: { id, title, posterUrl, mediaType, seriesId, seriesTitle,
'             seasonNumber, episodeNumber, seriesPosterUrl } }]
function Gravity_mapServerProgressItem(ctx as Object, rec as Dynamic) as Dynamic
    if not Utils_isAA(rec) then return invalid
    v = rec.video
    if not Utils_isAA(v) then v = rec
    item = Gravity_mapMedia(ctx, v, "movie")
    if item = invalid then return invalid
    p = Gravity_mapProgress(rec)
    if p = invalid or p.completed then return invalid
    item.progress = p.fraction
    item.position = p.position
    item.duration = p.duration
    item.seriesId = Utils_toStr(v.seriesId)
    item.subtitle = ""
    if item.kind = "episode"
        seriesPoster = Gravity_img(ctx, v.seriesPosterUrl)
        if seriesPoster <> "" then item.posterUrl = seriesPoster
        season = Utils_toInt(v.seasonNumber)
        ep = Utils_toInt(v.episodeNumber)
        if season > 0 and ep > 0 then item.subtitle = "T" + season.ToStr() + ":E" + ep.ToStr()
        seriesTitle = Utils_toStr(v.seriesTitle)
        if seriesTitle <> ""
            item.subtitle = (item.subtitle + " " + item.title).Trim()
            item.title = seriesTitle
        end if
    end if
    return item
end function
