' ============================================================
' GravityPlayback.brs - adaptador Gravity (etapa 2):
' detalhes de filme/série, temporadas, reprodução e progresso.
' Continua sendo parte do adaptador: só aqui se conhece o Gravity.
'
' Formatos confirmados no servidor:
'  videos.getById(id)            -> vídeo; episódio vem com mediaType
'                                   "series"/"novela" + seriesId/seasonNumber/episodeNumber
'  videos.getStreamUrl(id)       -> {url:"/api/stream/ID", type:"local"}
'  watchProgress.getProgress     -> registro ou null
'  videos.getSeriesSeasons(id)   -> [1, 2]
'  videos.getSeasonEpisodes      -> [{id,title,description,duration,thumbnailUrl,
'                                     episodeThumbnailUrl,episodeNumber,resolution}]
'  audioTracks / subtitleTracks  -> string JSON [{id,language,languageName,title,codec,forced}]
'  /api/subtitles/{videoId}/{i}  -> WebVTT (i = POSIÇÃO na lista, não o id)
' ============================================================

' ---------- Mapeamento de detalhes ----------

function Gravity_jsonList(v as Dynamic) as Object
    parsed = Utils_parseJsonField(v)
    if Utils_isArray(parsed) then return parsed
    return []
end function

function Gravity_seriesStatus(v as Dynamic) as String
    s = Utils_toStr(v).Trim()
    l = LCase(s)
    if l = "ended" then return "Finalizada"
    if l = "returning series" or l = "in production" then return "Em Produção"
    if l = "canceled" or l = "cancelled" then return "Cancelada"
    if l = "planned" then return "Planejada"
    if l = "pilot" then return "Piloto"
    return s
end function

' MediaItem + campos de detalhes
function Gravity_mapDetails(ctx as Object, v as Dynamic, defaultKind as String) as Dynamic
    item = Gravity_mapMedia(ctx, v, defaultKind)
    if item = invalid then return invalid

    genres = []
    for each g in Gravity_jsonList(v.genres)
        if Utils_isString(g) then genres.Push(g)
    end for
    item.genres = genres
    item.director = Utils_toStr(v.director)

    cast = []
    for each c in Gravity_jsonList(v.cast)
        if Utils_isAA(c) and cast.Count() < 12
            photo = Utils_toStr(Utils_first([c.profile_path, c.profilePath, c.photo]))
            ' Fotos do TMDB: w185 -> w92 (bem menor, economiza memória)
            photo = photo.Replace("/w185/", "/w92/")
            cast.Push({ name: Utils_toStr(c.name), photoUrl: photo })
        end if
    end for
    item.cast = cast

    audio = []
    for each a in Gravity_jsonList(v.audioTracks)
        if Utils_isAA(a)
            audio.Push({
                language: LCase(Utils_toStr(a.language))
                name: Utils_toStr(Utils_first([a.languageName, a.title, a.language]))
            })
        end if
    end for
    item.audioTracks = audio

    subs = []
    list = Gravity_jsonList(v.subtitleTracks)
    for i = 0 to list.Count() - 1
        t = list[i]
        if Utils_isAA(t)
            subs.Push({
                index: i
                language: LCase(Utils_toStr(t.language))
                name: Utils_toStr(Utils_first([t.languageName, t.title, t.language]))
                forced: Utils_isTrue(t.forced)
            })
        end if
    end for
    item.subtitleTracks = subs

    item.seriesStatus = Gravity_seriesStatus(v.seriesStatus)
    item.seasonCount = Utils_toInt(v.seasonCount)
    return item
end function

function Gravity_mapEpisode(ctx as Object, v as Dynamic, seriesId as String, season as Integer) as Dynamic
    if not Utils_isAA(v) then return invalid
    id = Utils_toStr(v.id)
    if id = "" then return invalid
    return {
        id: id
        kind: "episode"
        seriesId: seriesId
        season: season
        episode: Utils_toInt(v.episodeNumber)
        title: Utils_toStr(v.title)
        overview: Utils_toStr(v.description)
        durationSec: Utils_toInt(v.duration)
        thumbUrl: Gravity_img(ctx, Utils_first([v.episodeThumbnailUrl, v.thumbnailUrl]))
        resolution: Gravity_resolution(v.resolution)
        progress: 0.0
        position: 0
        completed: false
    }
end function

' ---------- Filme ----------

' params: { id, categoryId? }  -> { item, progress, related }
function Gravity_movieDetails(ctx as Object, params as Object) as Object
    id = Utils_toInt(params.id)
    if id <= 0 then return ApiClient_error("not_found", "Filme não encontrado.")
    catId = Utils_toInt(params.categoryId)
    calls = [
        { proc: "videos.getById", input: id }
        { proc: "watchProgress.getProgress", input: Gravity_input(["videoId", id]) }
    ]
    if catId > 0 then calls.Push({ proc: "videos.list", input: Gravity_input(["categoryId", catId, "limit", 15, "offset", 0, "mediaType", "movie"]) })
    r = Gravity_trpcQuery(ctx, calls)
    if not r.ok then return ApiClient_fail(r.error)
    e0 = r.results[0]
    if not e0.ok then return e0
    item = Gravity_mapDetails(ctx, e0.data, "movie")
    if item = invalid then return ApiClient_error("not_found", "Filme não encontrado.")

    progress = invalid
    if r.results[1].ok then progress = Gravity_mapProgress(r.results[1].data)

    relatedRaw = []
    if catId > 0
        if r.results[2].ok then relatedRaw = Gravity_listOf(r.results[2].data)
    else
        catId = Utils_toInt(item.categoryId)
        if catId > 0
            r2 = Gravity_trpcQuery(ctx, [{ proc: "videos.list", input: Gravity_input(["categoryId", catId, "limit", 15, "offset", 0, "mediaType", "movie"]) }])
            if r2.ok and r2.results[0].ok then relatedRaw = Gravity_listOf(r2.results[0].data)
        end if
    end if
    related = []
    for each rel in Gravity_mapList(ctx, relatedRaw, "movie")
        if rel.id <> item.id then related.Push(rel)
    end for

    return ApiClient_ok({ item: item, progress: progress, related: related })
end function

' ---------- Série / novela ----------

' params: { id, kind?, season? } -> { series, seasons, season, episodes }
function Gravity_seriesDetails(ctx as Object, params as Object) as Object
    id = Utils_toInt(params.id)
    if id <= 0 then return ApiClient_error("not_found", "Série não encontrada.")
    r = Gravity_trpcQuery(ctx, [
        { proc: "videos.getSeriesById", input: id }
        { proc: "videos.getSeriesSeasons", input: id }
    ])
    if not r.ok then return ApiClient_fail(r.error)
    e0 = r.results[0]
    if not e0.ok then return e0
    defaultKind = Utils_toStr(params.kind)
    if defaultKind <> "novela" then defaultKind = "series"
    series = Gravity_mapDetails(ctx, e0.data, defaultKind)
    if series = invalid then return ApiClient_error("not_found", "Série não encontrada.")

    seasons = []
    if r.results[1].ok and Utils_isArray(r.results[1].data)
        for each s in r.results[1].data
            if Utils_isNumber(s) or Utils_isString(s) then seasons.Push(Utils_toInt(s))
        end for
    end if
    seasons = Gravity_sortInts(seasons)
    if seasons.Count() = 0 then return ApiClient_ok({ series: series, seasons: [], season: 0, episodes: [] })

    season = seasons[0]
    wanted = Utils_toInt(params.season)
    for each s in seasons
        if s = wanted then season = wanted
    end for
    eps = Gravity_loadSeason(ctx, Utils_toStr(id), season)
    if not eps.ok then return eps
    return ApiClient_ok({ series: series, seasons: seasons, season: season, episodes: eps.data.episodes })
end function

' params: { seriesId, season } -> { season, episodes }
function Gravity_seasonEpisodes(ctx as Object, params as Object) as Object
    season = Utils_toInt(params.season)
    eps = Gravity_loadSeason(ctx, Utils_toStr(params.seriesId), season)
    if not eps.ok then return eps
    return ApiClient_ok({ season: season, episodes: eps.data.episodes })
end function

function Gravity_sortInts(list as Object) as Object
    out = []
    for each n in list
        insertAt = out.Count()
        for i = 0 to out.Count() - 1
            if n < out[i]
                insertAt = i
                exit for
            end if
        end for
        tmp = []
        for i = 0 to out.Count() - 1
            if i = insertAt then tmp.Push(n)
            tmp.Push(out[i])
        end for
        if insertAt = out.Count() then tmp.Push(n)
        out = tmp
    end for
    return out
end function

' Episódios da temporada + progresso de cada um (getBatchProgress)
function Gravity_loadSeason(ctx as Object, seriesId as String, season as Integer) as Object
    r = Gravity_trpcQuery(ctx, [{ proc: "videos.getSeasonEpisodes", input: Gravity_input(["seriesId", Utils_toInt(seriesId), "seasonNumber", season]) }])
    if not r.ok then return ApiClient_fail(r.error)
    e = r.results[0]
    if not e.ok then return e
    episodes = []
    ids = []
    for each v in Gravity_sortBy(Gravity_listOf(e.data), "episodeNumber")
        ep = Gravity_mapEpisode(ctx, v, seriesId, season)
        if ep <> invalid
            episodes.Push(ep)
            ids.Push(ep.id)
        end if
    end for
    if ids.Count() > 0
        pr = Gravity_progressBatch(ctx, { ids: ids })
        if pr.ok
            for each ep in episodes
                p = pr.data.progress[ep.id]
                if p <> invalid
                    ep.progress = p.fraction
                    ep.position = p.position
                    ep.completed = p.completed
                end if
            end for
        end if
    end if
    return ApiClient_ok({ episodes: episodes })
end function

' ---------- Reprodução ----------

' params: { id, connectionId } ->
'   { item, stream: {url, format, headers}, subtitles: [{url, language, name, forced}],
'     audioTracks: [{language, name}], progress }
function Gravity_playbackPrepare(ctx as Object, params as Object) as Object
    id = Utils_toInt(params.id)
    if id <= 0 then return ApiClient_error("not_found", "Vídeo não encontrado.")
    r = Gravity_trpcQuery(ctx, [
        { proc: "videos.getById", input: id }
        { proc: "videos.getStreamUrl", input: id }
        { proc: "watchProgress.getProgress", input: Gravity_input(["videoId", id]) }
    ])
    if not r.ok then return ApiClient_fail(r.error)
    e0 = r.results[0]
    if not e0.ok then return e0
    item = Gravity_mapDetails(ctx, e0.data, "movie")
    if item = invalid then return ApiClient_error("not_found", "Vídeo não encontrado.")

    e1 = r.results[1]
    if not e1.ok then return e1
    if not Utils_isAA(e1.data) then return ApiClient_error("bad_response", "O servidor não informou o endereço do vídeo.")
    streamType = LCase(Utils_toStr(e1.data.type))
    if streamType <> "local" and streamType <> ""
        return ApiClient_error("unsupported_format", "Formato não suportado (" + streamType + ").")
    end if
    path = Utils_toStr(e1.data.url)
    if path = "" then return ApiClient_error("bad_response", "O servidor não informou o endereço do vídeo.")
    url = Utils_joinUrl(ctx.base, path)
    connectionId = Utils_toStr(params.connectionId)
    if connectionId <> ""
        sep = "?"
        if Instr(1, url, "?") > 0 then sep = "&"
        url = url + sep + "connectionId=" + Utils_urlEncode(connectionId)
    end if

    headers = []
    cookie = Storage_getCookieHeader()
    if cookie <> "" then headers.Push("Cookie: " + cookie)

    subtitles = []
    for each t in item.subtitleTracks
        subtitles.Push({
            url: ctx.base + "/api/subtitles/" + id.ToStr() + "/" + t.index.ToStr()
            language: t.language
            name: t.name
            forced: t.forced
        })
    end for

    progress = invalid
    if r.results[2].ok then progress = Gravity_mapProgress(r.results[2].data)

    ' Arquivos do Dropbox chegam como application/octet-stream: formato sempre "mp4"
    return ApiClient_ok({
        item: item
        stream: { url: url, format: "mp4", headers: headers }
        subtitles: subtitles
        audioTracks: item.audioTracks
        progress: progress
    })
end function

' params: { seriesId, season, episode } -> { item: Episode | invalid }
' Próximo episódio da temporada; no fim, primeiro da próxima temporada.
function Gravity_nextEpisode(ctx as Object, params as Object) as Object
    seriesId = Utils_toStr(params.seriesId)
    sid = Utils_toInt(seriesId)
    season = Utils_toInt(params.season)
    episode = Utils_toInt(params.episode)
    if sid <= 0 then return ApiClient_ok({ item: invalid })
    r = Gravity_trpcQuery(ctx, [
        { proc: "videos.getSeasonEpisodes", input: Gravity_input(["seriesId", sid, "seasonNumber", season]) }
        { proc: "videos.getSeriesSeasons", input: sid }
    ])
    if not r.ok then return ApiClient_fail(r.error)
    if r.results[0].ok
        for each v in Gravity_sortBy(Gravity_listOf(r.results[0].data), "episodeNumber")
            if Utils_toInt(v.episodeNumber) > episode then return ApiClient_ok({ item: Gravity_mapEpisode(ctx, v, seriesId, season) })
        end for
    end if
    if not r.results[1].ok or not Utils_isArray(r.results[1].data) then return ApiClient_ok({ item: invalid })
    nextSeason = -1
    for each s in Gravity_sortInts(Gravity_intList(r.results[1].data))
        if s > season and nextSeason < 0 then nextSeason = s
    end for
    if nextSeason < 0 then return ApiClient_ok({ item: invalid })
    r2 = Gravity_trpcQuery(ctx, [{ proc: "videos.getSeasonEpisodes", input: Gravity_input(["seriesId", sid, "seasonNumber", nextSeason]) }])
    if r2.ok and r2.results[0].ok
        list = Gravity_sortBy(Gravity_listOf(r2.results[0].data), "episodeNumber")
        if list.Count() > 0 then return ApiClient_ok({ item: Gravity_mapEpisode(ctx, list[0], seriesId, nextSeason) })
    end if
    return ApiClient_ok({ item: invalid })
end function

function Gravity_intList(list as Object) as Object
    out = []
    for each v in list
        if Utils_isNumber(v) or Utils_isString(v) then out.Push(Utils_toInt(v))
    end for
    return out
end function

' ---------- Progresso e sessão ----------

' params: { id, position, duration } (segundos inteiros)
function Gravity_saveProgress(ctx as Object, params as Object) as Object
    input = Gravity_input(["videoId", Utils_toInt(params.id), "currentTime", Utils_toInt(params.position), "totalDuration", Utils_toInt(params.duration)])
    return Gravity_trpcMutation(ctx, "watchProgress.saveProgress", input)
end function

' params: { id }
function Gravity_markCompleted(ctx as Object, params as Object) as Object
    return Gravity_trpcMutation(ctx, "watchProgress.markCompleted", Gravity_input(["videoId", Utils_toInt(params.id)]))
end function

' A cada 30 s: histórico + heartbeat.
' params: { id, position, connectionId, title }
' "duration" de addToHistory = segundos assistidos até agora (posição atual).
function Gravity_playbackPing(ctx as Object, params as Object) as Object
    Gravity_trpcMutation(ctx, "videos.addToHistory", Gravity_input(["videoId", Utils_toInt(params.id), "duration", Utils_toInt(params.position)]))
    body = Gravity_input(["connectionId", Utils_toStr(params.connectionId), "deviceType", "Roku", "videoTitle", Utils_toStr(params.title)])
    hb = Gravity_rest(ctx, "POST", "/api/heartbeat", body)
    if not hb.ok then return ApiClient_fail(hb.error)
    return ApiClient_ok({})
end function

' Ao sair do player: salva a posição final e avisa o fim da sessão.
' params: { id, position, duration, connectionId, title }
function Gravity_playbackStop(ctx as Object, params as Object) as Object
    if Utils_toInt(params.position) > 0 then Gravity_saveProgress(ctx, params)
    body = Gravity_input(["connectionId", Utils_toStr(params.connectionId), "deviceType", "Roku", "videoTitle", Utils_toStr(params.title), "stopped", true])
    Gravity_rest(ctx, "POST", "/api/heartbeat", body)
    return ApiClient_ok({})
end function

' ---------- Continuar assistindo pelo histórico do servidor ----------
' videos.getWatchHistory(limite) -> [{id, videoId, watchedAt, duration, video:{id,title,thumbnailUrl,duration}}]
' + getBatchProgress (filtra os não concluídos) + getById em lote (série/temporada/episódio)
' + getSeriesById em lote (nome e pôster da série).
' Retorna invalid se o servidor não tiver o histórico (o app cai para o histórico local).
function Gravity_continueFromHistory(ctx as Object) as Dynamic
    r = Gravity_trpcQuery(ctx, [{ proc: "videos.getWatchHistory", input: 100 }])
    if not r.ok then return invalid
    e = r.results[0]
    if not e.ok
        if e.error.code = "auth" then return e
        return invalid
    end if

    seen = {}
    ids = []
    for each h in Gravity_listOf(e.data)
        if Utils_isAA(h)
            vid = Utils_toStr(h.videoId)
            if vid = "" and Utils_isAA(h.video) then vid = Utils_toStr(h.video.id)
            if vid <> "" and not seen.DoesExist(vid) and ids.Count() < 60
                seen[vid] = true
                ids.Push(vid)
            end if
        end if
    end for
    if ids.Count() = 0 then return ApiClient_ok({ items: [], source: "history" })

    pr = Gravity_progressBatch(ctx, { ids: ids })
    if not pr.ok
        if pr.error.code = "auth" then return pr
        return invalid
    end if
    progress = pr.data.progress
    cands = []
    for each id in ids
        p = progress[id]
        if p <> invalid and not p.completed and p.position > 10 then cands.Push({ id: id, p: p })
    end for
    cands = Gravity_sortByUpdatedDesc(cands)
    if cands.Count() = 0 then return ApiClient_ok({ items: [], source: "history" })
    while cands.Count() > 24
        cands.Pop()
    end while

    calls = []
    for each c in cands
        calls.Push({ proc: "videos.getById", input: Utils_toInt(c.id) })
    end for
    d = Gravity_trpcQuery(ctx, calls)
    if not d.ok then return invalid

    items = []
    seriesSeen = {}
    seriesIds = []
    for i = 0 to cands.Count() - 1
        res = d.results[i]
        if res.ok
            item = Gravity_mapMedia(ctx, res.data, "movie")
            if item <> invalid and items.Count() < 20
                keep = true
                if item.kind = "episode"
                    if seriesSeen.DoesExist(item.seriesId)
                        keep = false
                    else
                        seriesSeen[item.seriesId] = true
                        seriesIds.Push(item.seriesId)
                    end if
                end if
                if keep
                    p = cands[i].p
                    item.progress = p.fraction
                    item.position = p.position
                    item.duration = p.duration
                    item.subtitle = ""
                    items.Push(item)
                end if
            end if
        end if
    end for

    if seriesIds.Count() > 0
        calls = []
        for each sid in seriesIds
            calls.Push({ proc: "videos.getSeriesById", input: Utils_toInt(sid) })
        end for
        s = Gravity_trpcQuery(ctx, calls)
        info = {}
        if s.ok
            for i = 0 to seriesIds.Count() - 1
                if s.results[i].ok and Utils_isAA(s.results[i].data)
                    sd = s.results[i].data
                    info[seriesIds[i]] = { title: Utils_toStr(sd.title), poster: Gravity_img(ctx, sd.posterUrl) }
                end if
            end for
        end if
        for each item in items
            if item.kind = "episode"
                item.subtitle = "T" + item.season.ToStr() + ":E" + item.episode.ToStr() + " • " + item.title
                si = info[item.seriesId]
                if si <> invalid
                    if si.title <> "" then item.title = si.title
                    if si.poster <> "" then item.posterUrl = si.poster
                end if
            end if
        end for
    end if
    return ApiClient_ok({ items: items, source: "history" })
end function

' Ordena [{id, p:{updatedAt}}] do mais recente para o mais antigo (datas ISO)
function Gravity_sortByUpdatedDesc(list as Object) as Object
    out = []
    for each c in list
        insertAt = out.Count()
        for i = 0 to out.Count() - 1
            if c.p.updatedAt > out[i].p.updatedAt
                insertAt = i
                exit for
            end if
        end for
        tmp = []
        for i = 0 to out.Count() - 1
            if i = insertAt then tmp.Push(c)
            tmp.Push(out[i])
        end for
        if insertAt = out.Count() then tmp.Push(c)
        out = tmp
    end for
    return out
end function
