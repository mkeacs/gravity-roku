' ============================================================
' SeriesDetailsScreen.brs - série ou novela.
' Áreas de foco: "play" | "seasons" | "episodes".
' ============================================================

sub init()
    m.backdrop = m.top.findNode("backdrop")
    m.body = m.top.findNode("body")
    m.kindLabel = m.top.findNode("kindLabel")
    m.titleLabel = m.top.findNode("titleLabel")
    m.meta = m.top.findNode("meta")
    m.star = m.top.findNode("star")
    m.ratingLabel = m.top.findNode("ratingLabel")
    m.metaLabel = m.top.findNode("metaLabel")
    m.genresLabel = m.top.findNode("genresLabel")
    m.overviewLabel = m.top.findNode("overviewLabel")
    m.castLabel = m.top.findNode("castLabel")
    m.playBtn = m.top.findNode("playBtn")
    m.seasonsMenu = m.top.findNode("seasons")
    m.seasonStatus = m.top.findNode("seasonStatus")
    m.episodesGrid = m.top.findNode("episodes")
    m.loading = m.top.findNode("loading")
    m.errorView = m.top.findNode("errorView")
    m.seasonTimer = m.top.findNode("seasonTimer")
    m.scrollAnim = m.top.findNode("scrollAnim")
    m.scrollInterp = m.top.findNode("scrollInterp")

    m.started = false
    m.seriesId = ""
    m.kind = ""
    m.series = invalid
    m.seasons = []
    m.season = 0
    m.episodes = []
    m.resumeEp = invalid
    m.area = "play"
    m.seasonsY = 600
    m.pendingSeason = -1
    m.focusEpisodesAfterLoad = false
    m.jumpToResume = true

    m.playBtn.observeField("selected", "onPlay")
    m.seasonsMenu.observeField("selected", "onSeasonSelected")
    m.seasonsMenu.observeField("focusedId", "onSeasonFocused")
    m.seasonTimer.observeField("fire", "onSeasonTimer")
    m.episodesGrid.observeField("itemSelected", "onEpisodeSelected")
    m.errorView.observeField("action", "onErrorAction")
    m.top.observeField("lifecycle", "onLifecycle")
end sub

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        if not m.started
            m.started = true
            load()
        else
            refreshAfterPlayback()
            restoreFocus()
        end if
    else if state = "close"
        Api_cancelAll()
        m.seasonTimer.control = "stop"
        m.episodesGrid.content = invalid
        m.backdrop.uri = ""
    end if
end sub

' Entrada mais recente do histórico local para esta série
function historyForSeries() as Dynamic
    user = Storage_getUser()
    if user = invalid or m.seriesId = "" then return invalid
    for each e in History_list(user.id)
        if Utils_isAA(e) and Utils_toStr(e.seriesId) = m.seriesId then return e
    end for
    return invalid
end function

sub load()
    p = m.top.params
    item = invalid
    if Utils_isAA(p) then item = p.item
    if not Utils_isAA(item)
        showError("Série não encontrada.")
        return
    end if
    m.seriesId = Utils_toStr(item.id)
    m.kind = Utils_toStr(item.kind)
    m.titleLabel.text = Utils_toStr(item.title)
    if Utils_toStr(item.backdropUrl) <> "" then m.backdrop.uri = item.backdropUrl

    params = { id: m.seriesId, kind: m.kind }
    hist = historyForSeries()
    if hist <> invalid and Utils_toInt(hist.season) > 0 then params.season = Utils_toInt(hist.season)

    m.errorView.visible = false
    m.loading.text = ""
    m.loading.visible = true
    m.top.setFocus(true)
    Api_run("details.series", params, "onDetails")
end sub

sub onDetails(event as Object)
    r = Api_take(event)
    m.loading.visible = false
    if not r.response.ok
        showError(Api_errorMessage(r.response))
        return
    end if
    d = r.response.data
    m.series = d.series
    m.seasons = d.seasons
    m.season = Utils_toInt(d.season)
    m.episodes = d.episodes
    render()
    renderSeasons()
    renderEpisodes()
    computeResume()
    layout()
    setArea("play")
end sub

sub showError(msg as String)
    m.loading.visible = false
    m.errorView.title = "Não foi possível abrir"
    m.errorView.message = msg
    m.errorView.visible = true
    m.errorView.setFocus(true)
end sub

sub onErrorAction(event as Object)
    action = event.getData()
    if action = "retry"
        load()
    else if action = "settings"
        Nav_push("SettingsScreen", {})
    end if
end sub

' ---------- Renderização ----------

sub render()
    s = m.series
    if Utils_toStr(s.backdropUrl) <> "" then m.backdrop.uri = s.backdropUrl
    if s.kind = "novela" or m.kind = "novela"
        m.kindLabel.text = "NOVELA"
    else
        m.kindLabel.text = "SÉRIE"
    end if
    m.titleLabel.text = s.title

    metaX = 0
    if s.rating <> ""
        m.star.visible = true
        m.ratingLabel.visible = true
        m.ratingLabel.text = s.rating
        metaX = 38 + m.ratingLabel.boundingRect().width + 28
    else
        m.star.visible = false
        m.ratingLabel.visible = false
    end if
    parts = []
    if s.year <> "" then parts.Push(s.year)
    n = m.seasons.Count()
    if n = 1
        parts.Push("1 temporada")
    else if n > 1
        parts.Push(n.ToStr() + " temporadas")
    end if
    if s.episodeCount > 0 then parts.Push(s.episodeCount.ToStr() + " episódios")
    if s.seriesStatus <> "" then parts.Push(s.seriesStatus)
    m.metaLabel.text = parts.Join("   •   ")
    m.metaLabel.translation = [metaX, 0]

    m.genresLabel.text = s.genres.Join("  •  ")
    m.overviewLabel.text = s.overview
    names = []
    for each c in s.cast
        if names.Count() < 6 then names.Push(c.name)
    end for
    if names.Count() > 0
        m.castLabel.text = "Elenco: " + names.Join(", ")
    else
        m.castLabel.text = ""
    end if
end sub

function seasonTitle(n as Integer) as String
    if n = 0 then return "Especiais"
    return "Temporada " + n.ToStr()
end function

sub renderSeasons()
    items = []
    for each n in m.seasons
        items.Push({ id: n.ToStr(), title: seasonTitle(n) })
    end for
    m.seasonsMenu.items = items
    m.seasonsMenu.activeId = m.season.ToStr()
end sub

sub renderEpisodes()
    root = CreateObject("roSGNode", "ContentNode")
    for each ep in m.episodes
        root.appendChild(Content_episode(ep))
    end for
    m.episodesGrid.content = root
    if m.episodes.Count() = 0
        m.seasonStatus.text = "Nenhum episódio disponível nesta temporada."
        m.seasonStatus.visible = true
    else
        m.seasonStatus.visible = false
    end if
end sub

' Decide qual episódio o botão principal toca
sub computeResume()
    m.resumeEp = invalid
    m.resumeIndex = 0
    count = m.episodes.Count()
    if count = 0
        m.playBtn.visible = false
        return
    end if
    m.playBtn.visible = true

    ' 1) Último episódio tocado (histórico local), se for desta temporada
    hist = historyForSeries()
    if hist <> invalid and Utils_toInt(hist.season) = m.season
        for i = 0 to count - 1
            if m.episodes[i].id = Utils_toStr(hist.id)
                if not m.episodes[i].completed
                    setResume(i)
                else if i + 1 < count
                    setResume(i + 1)
                end if
                exit for
            end if
        end for
    end if
    ' 2) Primeiro episódio em andamento
    if m.resumeEp = invalid
        for i = 0 to count - 1
            ep = m.episodes[i]
            if ep.position > 10 and not ep.completed
                setResume(i)
                exit for
            end if
        end for
    end if
    ' 3) Primeiro não concluído (ou o primeiro da temporada)
    if m.resumeEp = invalid
        for i = 0 to count - 1
            if not m.episodes[i].completed
                setResume(i)
                exit for
            end if
        end for
    end if
    if m.resumeEp = invalid then setResume(0)

    ep = m.resumeEp
    label = "T" + m.season.ToStr() + ":E" + ep.episode.ToStr()
    if ep.position > 10 and not ep.completed
        m.playBtn.text = "Continuar " + label
    else
        m.playBtn.text = "Assistir " + label
    end if
end sub

sub setResume(i as Integer)
    m.resumeEp = m.episodes[i]
    m.resumeIndex = i
end sub

sub layout()
    y = 130 + m.titleLabel.boundingRect().height + 14
    m.meta.translation = [100, y]
    y = y + 50
    if m.genresLabel.text <> ""
        m.genresLabel.translation = [100, y]
        y = y + 44
    end if
    y = y + 6
    m.overviewLabel.translation = [100, y]
    if m.overviewLabel.text <> "" then y = y + m.overviewLabel.boundingRect().height + 18
    if m.castLabel.text <> ""
        m.castLabel.translation = [100, y]
        y = y + 50
    end if
    if y < 560 then y = 560
    m.playBtn.translation = [100, y]
    y = y + 120
    m.seasonsY = y
    m.seasonsMenu.translation = [100, y]
    m.seasonStatus.translation = [100, y + 80]
    m.episodesGrid.translation = [100, y + 80]
end sub

' ---------- Foco ----------

sub setArea(area as String)
    m.area = area
    if area = "seasons" and m.seasons.Count() > 0
        scrollTo(-(m.seasonsY - 110))
        m.seasonsMenu.setFocus(true)
    else if area = "episodes" and m.episodes.Count() > 0
        scrollTo(-(m.seasonsY - 110))
        if m.jumpToResume
            m.jumpToResume = false
            m.episodesGrid.jumpToItem = m.resumeIndex
        end if
        m.episodesGrid.setFocus(true)
    else
        m.area = "play"
        scrollTo(0)
        if m.playBtn.visible
            m.playBtn.setFocus(true)
        else if m.seasons.Count() > 0
            m.area = "seasons"
            m.seasonsMenu.setFocus(true)
        else
            m.top.setFocus(true)
        end if
    end if
end sub

sub scrollTo(y as Integer)
    if y > 0 then y = 0
    current = m.body.translation
    if current[1] = y then return
    m.scrollAnim.control = "stop"
    m.scrollInterp.keyValue = [[0, current[1]], [0, y]]
    m.scrollAnim.control = "start"
end sub

sub restoreFocus()
    if m.errorView.visible
        m.errorView.setFocus(true)
    else if m.loading.visible
        m.top.setFocus(true)
    else
        setArea(m.area)
    end if
end sub

' ---------- Temporadas ----------

sub onSeasonFocused(event as Object)
    m.pendingSeason = Utils_toInt(event.getData())
    m.seasonTimer.control = "stop"
    m.seasonTimer.control = "start"
end sub

sub onSeasonTimer()
    if m.pendingSeason >= 0 and m.pendingSeason <> m.season then loadSeason(m.pendingSeason, false)
end sub

sub onSeasonSelected(event as Object)
    n = Utils_toInt(event.getData())
    m.seasonTimer.control = "stop"
    if n = m.season
        setArea("episodes")
    else
        loadSeason(n, true)
    end if
end sub

sub loadSeason(n as Integer, focusEpisodes as Boolean)
    m.season = n
    m.seasonsMenu.activeId = n.ToStr()
    m.focusEpisodesAfterLoad = focusEpisodes
    m.episodesGrid.content = CreateObject("roSGNode", "ContentNode")
    m.seasonStatus.text = "Carregando episódios..."
    m.seasonStatus.visible = true
    Api_run("details.season", { seriesId: m.seriesId, season: n }, "onSeason", { season: n })
end sub

sub onSeason(event as Object)
    r = Api_take(event)
    if Utils_toInt(r.context.season) <> m.season then return
    if not r.response.ok
        m.seasonStatus.text = Api_errorMessage(r.response)
        m.seasonStatus.visible = true
        return
    end if
    m.episodes = r.response.data.episodes
    if not Utils_isArray(m.episodes) then m.episodes = []
    renderEpisodes()
    computeResume()
    m.jumpToResume = true
    if m.focusEpisodesAfterLoad and m.episodes.Count() > 0 then setArea("episodes")
    m.focusEpisodesAfterLoad = false
end sub

' Depois do player: recarrega a temporada do último episódio tocado
sub refreshAfterPlayback()
    if m.series = invalid then return
    target = m.season
    hist = historyForSeries()
    if hist <> invalid
        hs = Utils_toInt(hist.season)
        for each s in m.seasons
            if s = hs then target = hs
        end for
    end if
    loadSeason(target, m.area = "episodes")
end sub

' ---------- Reprodução ----------

sub playEpisode(ep as Object)
    if not Utils_isAA(ep) then return
    Nav_push("PlayerScreen", { id: ep.id, seriesTitle: m.series.title, startOver: false })
end sub

sub onPlay()
    playEpisode(m.resumeEp)
end sub

sub onEpisodeSelected(event as Object)
    idx = event.getData()
    if idx >= 0 and idx < m.episodes.Count() then playEpisode(m.episodes[idx])
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.loading.visible or m.errorView.visible then return false
    if m.area = "play"
        if key = "down" and m.seasons.Count() > 0
            setArea("seasons")
            return true
        end if
    else if m.area = "seasons"
        if key = "up" or key = "back"
            setArea("play")
            return true
        else if key = "down"
            if m.episodes.Count() > 0 then setArea("episodes")
            return true
        end if
    else if m.area = "episodes"
        if key = "up"
            setArea("seasons")
            return true
        else if key = "back"
            setArea("play")
            return true
        end if
    end if
    return false
end function
