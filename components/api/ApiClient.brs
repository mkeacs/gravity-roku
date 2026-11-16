' ============================================================
' ApiClient.brs - fachada da API usada pelas telas (via ApiTask).
'
' As telas NUNCA conhecem endpoints ou formatos do servidor: elas pedem
' uma "operação" e recebem modelos internos. Para suportar outro tipo de
' servidor basta escrever um novo adaptador (ex.: JellyfinAdapter.brs)
' que implemente as mesmas operações e registrá-lo em ApiClient_execute.
'
' Resposta padrão de toda operação:
'   { ok: true,  data: <objeto>, error: invalid }
'   { ok: false, data: invalid,  error: { code, message, status } }
'
' Códigos de erro: offline | timeout | auth | forbidden | not_found |
'   bad_request | server | bad_response | not_gravity | no_server |
'   invalid_url | unsupported
'
' ------------------------------------------------------------
' MODELOS INTERNOS
' MediaItem: {
'   id, kind ("movie"|"series"|"novela"|"episode"), title, originalTitle,
'   year, rating ("7.5" ou ""), posterUrl, backdropUrl, thumbUrl (URLs
'   absolutas ou ""), overview, resolution, episodeCount, durationSec,
'   runtimeMin, categoryId, progress (0..1)
' }
' Channel: { id, kind: "channel", title, logoUrl, streamUrl, group, lowLatency }
' Section: { id, title, rowType ("poster"|"channel"), items: [..] | invalid,
'            lazy: { op, params } | invalid }
' User:    { id, name }
' Progress:{ position, duration, fraction, completed }
'
' ------------------------------------------------------------
' OPERAÇÕES (etapa 1)
'   server.probe        {url}                   -> {serverType, url}
'   auth.me             {}                      -> {user: User|invalid}
'   auth.login          {username, password}    -> {user}
'   auth.logout         {}                      -> {}
'   home.featured       {}                      -> {items: [MediaItem]}
'   home.sections       {}                      -> {sections: [Section]}
'   catalog.movies      {offset, limit, categoryId?, search?} -> {items, hasMore, nextOffset}
'   catalog.series      {kind, offset, limit, search?}        -> {items, hasMore, nextOffset}
'   catalog.categories  {}                      -> {categories: [{id, name}]}
'   progress.continueWatching {entries}         -> {items: [MediaItem + position/duration/subtitle], source: "server"|"history"|"local"}
'   progress.batch      {ids: [..]}             -> {progress: {<id>: Progress}}
'
' OPERAÇÕES (etapa 2)
'   details.movie       {id, categoryId?}       -> {item: Details, progress, related: [MediaItem]}
'   details.series      {id, kind?, season?}    -> {series: Details, seasons: [1,2], season, episodes: [Episode]}
'   details.season      {seriesId, season}      -> {season, episodes: [Episode]}
'   playback.prepare    {id, connectionId}      -> {item: Details, stream: {url, format, headers},
'                                                   subtitles: [{url, language, name, forced}],
'                                                   audioTracks: [{language, name}], progress}
'   playback.nextEpisode {seriesId, season, episode} -> {item: Episode | invalid}
'   playback.saveProgress {id, position, duration}
'   playback.markCompleted {id}
'   playback.ping       {id, position, connectionId, title}   (a cada 30 s)
'   playback.stop       {id, position, duration, connectionId, title}
'
' Details = MediaItem + { genres: [..], director, cast: [{name, photoUrl}],
'   audioTracks, subtitleTracks: [{index, language, name, forced}],
'   seriesStatus, seasonCount, categoryName }
' MediaItem de episódio: kind "episode" + seriesId, seriesKind, season, episode
' Episode: { id, kind: "episode", seriesId, season, episode, title, overview,
'   durationSec, thumbUrl, resolution, progress, position, completed }
'
' OPERAÇÕES (etapa 3)
'   live.channels       {}            -> {groups: [{id, name, count}], channels: [Channel]}
'   live.prepare        {}            -> {headers: ["Cookie: .."], guide: Guide}
'   live.guide          {}            -> {guide: Guide}
'   live.close          {channelId}   (ao sair de um canal)
'   search.all          {query}       -> {query, movies, series, novelas}
'
' Channel (completo): { id, kind: "channel", title, logoUrl, group, lowLatency,
'   proxyUrl (preferida), streamUrl (reserva se o proxy falhar) }
' Guide: { <channelId>: { now: Program|invalid, upcoming: Program|invalid } }
' Program: { title, startText ("20:00"), endText, startSec, endSec }
' ============================================================

function ApiClient_execute(request as Object) as Object
    op = Utils_toStr(request.op)
    params = request.params
    if not Utils_isAA(params) then params = {}

    adapter = Storage_getServerType()
    if adapter = "gravity" then return Gravity_execute(op, params)
    ' Futuro: if adapter = "outro" then return Outro_execute(op, params)
    return ApiClient_error("unsupported", "Tipo de servidor não suportado: " + adapter)
end function

function ApiClient_ok(data as Dynamic) as Object
    return { ok: true, data: data, error: invalid }
end function

function ApiClient_errorObj(code as String, message as String, status = 0 as Integer) as Object
    return { code: code, message: message, status: status }
end function

function ApiClient_error(code as String, message as String, status = 0 as Integer) as Object
    return { ok: false, data: invalid, error: ApiClient_errorObj(code, message, status) }
end function

function ApiClient_fail(errorObj as Object) as Object
    return { ok: false, data: invalid, error: errorObj }
end function
