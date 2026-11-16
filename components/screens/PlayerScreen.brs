' ============================================================
' PlayerScreen.brs
' - streamFormat sempre "mp4"; header Cookie no ContentNode (HttpHeaders)
' - ?connectionId=conn_<timestamp>_<aleatório> (o mesmo do heartbeat)
' - Retoma do progresso salvo; "Começar do início" ignora o progresso
' - A cada 10 s: saveProgress ; ao passar de 90%: markCompleted
' - A cada 30 s: addToHistory + heartbeat ; ao sair: heartbeat stopped
' - Áudio: prefere português ; legenda "forced" ativada automaticamente
' - Episódios: contagem de 10 s e próximo episódio (vira a temporada)
' ============================================================

sub init()
    m.video = m.top.findNode("video")
    m.hint = m.top.findNode("hint")
    m.trackMenu = m.top.findNode("trackMenu")
    m.nextOverlay = m.top.findNode("nextOverlay")
    m.loading = m.top.findNode("loading")
    m.errorView = m.top.findNode("errorView")
    m.saveTimer = m.top.findNode("saveTimer")
    m.pingTimer = m.top.findNode("pingTimer")
    m.hintTimer = m.top.findNode("hintTimer")
    m.diagTimer = m.top.findNode("diagTimer")
    m.diagTimer.observeField("fire", "onDiagTimer")

    m.video.notificationInterval = 1
    m.video.observeField("state", "onVideoState")
    m.video.observeField("position", "onPosition")
    m.video.observeField("availableAudioTracks", "onAudioTracks")
    m.video.observeField("availableSubtitleTracks", "onSubtitleTracks")
    m.saveTimer.observeField("fire", "onSaveTimer")
    m.pingTimer.observeField("fire", "onPingTimer")
    m.hintTimer.observeField("fire", "onHintTimer")
    m.trackMenu.observeField("selection", "onTrackSelection")
    m.trackMenu.observeField("closed", "onTrackMenuClosed")
    m.nextOverlay.observeField("result", "onNextResult")
    m.errorView.observeField("action", "onErrorAction")
    m.top.observeField("lifecycle", "onLifecycle")

    m.prevCaptionMode = m.video.globalCaptionMode
    m.connectionId = "conn_" + Utils_nowMsString() + "_" + Utils_randomToken(8)
    m.started = false
    m.item = invalid
    m.subtitles = []
    m.audioMeta = []
    m.seriesTitle = ""
    m.retryPosition = 0
    m.playStarted = false
    m.proxy = invalid
    m.prepared = invalid
    m.resumeAt = 0
    m.urlSet = false
end sub

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        if not m.started
            m.started = true
            begin()
        else
            restoreFocus()
        end if
    else if state = "close"
        closeSession()
    end if
end sub

sub begin()
    p = m.top.params
    if not Utils_isAA(p) then p = {}
    id = Utils_toStr(p.id)
    if id = "" and Utils_isAA(p.item) then id = Utils_toStr(p.item.id)
    m.seriesTitle = Utils_toStr(p.seriesTitle)
    if id = ""
        showError("Vídeo não informado.")
        return
    end if
    startPlayback(id, Utils_isTrue(p.startOver))
end sub

sub startPlayback(id as String, startOver as Boolean)
    m.currentId = id
    m.startOver = startOver
    m.item = invalid
    m.nextEpisode = invalid
    m.completedSent = false
    m.playStarted = false
    m.lastPosition = 0
    m.lastDuration = 0
    m.lastSaved = -1
    m.audioChosen = false
    m.audioIndex = -1
    m.subIndex = -1
    m.subtitles = []
    m.audioMeta = []
    m.saveTimer.control = "stop"
    m.pingTimer.control = "stop"
    stopProxy()
    m.prepared = invalid
    m.urlSet = false
    m.errorView.visible = false
    m.nextOverlay.callFunc("cancelCountdown", {})
    m.loading.text = ""
    m.loading.visible = true
    m.diagTicks = 0
    m.diagTimer.control = "start"
    m.top.setFocus(true)
    Api_run("playback.prepare", { id: id, connectionId: m.connectionId }, "onPrepared")
end sub

sub onPrepared(event as Object)
    r = Api_take(event)
    if not r.response.ok
        showError(Api_errorMessage(r.response))
        return
    end if
    d = r.response.data
    m.item = d.item
    m.subtitles = d.subtitles
    if not Utils_isArray(m.subtitles) then m.subtitles = []
    m.audioMeta = d.audioTracks
    if not Utils_isArray(m.audioMeta) then m.audioMeta = []

    ' Posição inicial
    resume = 0
    pr = d.progress
    if not m.startOver and Utils_isAA(pr)
        if not pr.completed and pr.position > 10 then resume = pr.position
        ' Já passou de 90% (ou faltam menos de 30 s): conta como assistido, começa do início
        if pr.duration > 0 and (resume > pr.duration - 30 or resume >= pr.duration * 0.9) then resume = 0
    end if
    if m.retryPosition > 0
        resume = m.retryPosition
        m.retryPosition = 0
    end if
    m.prepared = d
    m.resumeAt = resume

    ' O /api/stream do Gravity corta as respostas; o proxy local entrega o
    ' arquivo inteiro ao player (ver api/StreamProxy.xml).
    if d.stream.format = "mp4" and LCase(Left(d.stream.url, 4)) = "http"
        startProxy(d.stream)
    else
        playUrl(d.stream.url)
    end if
end sub

sub startProxy(stream as Object)
    stopProxy()
    m.proxy = CreateObject("roSGNode", "StreamProxy")
    if m.proxy = invalid
        playUrl(stream.url)
        return
    end if
    m.proxy.upstreamUrl = stream.url
    if Utils_isArray(stream.headers) then m.proxy.headers = stream.headers
    m.proxy.observeField("proxyState", "onProxyState")
    m.proxy.control = "RUN"
end sub

sub onProxyState(event as Object)
    state = event.getData()
    if m.prepared = invalid or m.proxy = invalid then return
    if m.urlSet then return
    if state = "ready"
        playUrl(m.proxy.localUrl)
    else if state = "failed"
        Utils_log("proxy indisponível (" + m.proxy.errorText + "); tocando direto do servidor")
        playDirect()
    end if
end sub

sub playDirect()
    if m.prepared = invalid or m.urlSet then return
    url = m.prepared.stream.url
    stopProxy()
    playUrl(url)
end sub

sub stopProxy()
    if m.proxy <> invalid
        m.proxy.unobserveField("proxyState")
        m.proxy.quit = true
        m.proxy = invalid
    end if
end sub

sub playUrl(url as String)
    m.urlSet = true
    d = m.prepared
    resume = m.resumeAt
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.streamFormat = d.stream.format
    content.title = displayTitle()
    if Utils_isArray(d.stream.headers) and d.stream.headers.Count() > 0 then content.HttpHeaders = d.stream.headers
    if resume > 0 then content.PlayStart = resume

    tracks = []
    for each s in m.subtitles
        desc = s.name
        if s.forced then desc = desc + " (forçada)"
        tracks.Push({ Language: s.language, TrackName: s.url, Description: desc })
    end for
    if tracks.Count() > 0 then content.SubtitleTracks = tracks

    ' Legenda forçada é ativada automaticamente
    m.subIndex = -1
    for i = 0 to m.subtitles.Count() - 1
        if m.subtitles[i].forced
            m.subIndex = i
            exit for
        end if
    end for

    m.video.content = content
    m.video.control = "play"
    m.video.setFocus(true)
    showHint()
    rememberInHistory()

    if m.item.kind = "episode" and m.item.seriesId <> ""
        Api_run("playback.nextEpisode", { seriesId: m.item.seriesId, season: m.item.season, episode: m.item.episode }, "onNextEpisode")
    end if
end sub

function episodeLabel(season as Integer, episode as Integer) as String
    return "T" + season.ToStr() + ":E" + episode.ToStr()
end function

function displayTitle() as String
    if m.item = invalid then return ""
    if m.item.kind = "episode"
        label = episodeLabel(m.item.season, m.item.episode) + " • " + m.item.title
        if m.seriesTitle <> "" then return m.seriesTitle + " - " + label
        return label
    end if
    return m.item.title
end function

' Histórico local para o "Continuar assistindo" (por usuário)
sub rememberInHistory()
    user = Storage_getUser()
    if user = invalid or m.item = invalid then return
    it = m.item
    if it.kind = "episode"
        title = m.seriesTitle
        if title = "" then title = it.title
        History_add(user.id, {
            id: it.id
            kind: "episode"
            title: title
            poster: it.posterUrl
            seriesId: it.seriesId
            season: it.season
            episode: it.episode
            subtitle: episodeLabel(it.season, it.episode) + " • " + it.title
        })
    else
        History_add(user.id, { id: it.id, kind: "movie", title: it.title, poster: it.posterUrl })
    end if
end sub

sub onNextEpisode(event as Object)
    r = Api_take(event)
    if r.response.ok and Utils_isAA(r.response.data) and Utils_isAA(r.response.data.item)
        m.nextEpisode = r.response.data.item
    end if
end sub

' ---------- Estado do vídeo ----------

sub onVideoState(event as Object)
    state = event.getData()
    Utils_log("video state: " + state)
    if state = "playing"
        m.loading.visible = false
        m.diagTimer.control = "stop"
        if not m.playStarted
            m.playStarted = true
            m.saveTimer.control = "start"
            m.pingTimer.control = "start"
            applySubtitle()
            sendPing()
        end if
    else if state = "error"
        detail = Utils_toStr(m.video.errorMsg)
        code = Utils_toStr(m.video.errorCode)
        msg = "Não foi possível reproduzir este vídeo. Verifique se o servidor está ligado e tente de novo."
        if detail <> "" or code <> "" then msg = msg + chr(10) + "(" + detail + " " + code + ")"
        showError(msg)
    else if state = "finished"
        if m.errorView.visible then return
        ' "finished" muito antes do fim = conexão interrompida, não fim do vídeo
        dur = currentDuration()
        if dur > 0 and m.lastPosition < dur * 0.9 and m.lastPosition < dur - 120
            Utils_log("finished prematuro em " + m.lastPosition.ToStr() + "s de " + dur.ToStr() + "s")
            showError("A reprodução foi interrompida antes do fim. Verifique a conexão com o servidor e tente de novo.")
            return
        end if
        onFinished()
    end if
end sub

sub onPosition()
    curPos = m.video.position
    dur = m.video.duration
    if curPos > 0 then m.lastPosition = Int(curPos)
    if dur > 0 then m.lastDuration = Int(dur)
    if not m.completedSent and dur > 0 and curPos / dur >= 0.9
        m.completedSent = true
        Api_background("playback.markCompleted", { id: m.currentId })
    end if
end sub

function currentDuration() as Integer
    if m.lastDuration > 0 then return m.lastDuration
    if m.item <> invalid then return Utils_toInt(m.item.durationSec)
    return 0
end function

sub onSaveTimer()
    if m.lastPosition <= 0 or m.lastPosition = m.lastSaved then return
    m.lastSaved = m.lastPosition
    Api_background("playback.saveProgress", { id: m.currentId, position: m.lastPosition, duration: currentDuration() })
end sub

sub onPingTimer()
    sendPing()
end sub

sub sendPing()
    Api_background("playback.ping", { id: m.currentId, position: m.lastPosition, connectionId: m.connectionId, title: displayTitle() })
end sub

sub onFinished()
    m.saveTimer.control = "stop"
    m.pingTimer.control = "stop"
    dur = currentDuration()
    if dur > 0
        m.lastPosition = dur
        Api_background("playback.saveProgress", { id: m.currentId, position: dur, duration: dur })
    end if
    if not m.completedSent
        m.completedSent = true
        Api_background("playback.markCompleted", { id: m.currentId })
    end if
    if m.nextEpisode <> invalid
        ep = m.nextEpisode
        title = episodeLabel(ep.season, ep.episode) + " • " + ep.title
        if m.seriesTitle <> "" then title = m.seriesTitle + " - " + title
        m.nextOverlay.callFunc("start", { title: title, seconds: 10 })
    else
        Nav_pop()
    end if
end sub

sub onNextResult(event as Object)
    result = event.getData()
    if m.errorView.visible then return
    if result = "play" and m.nextEpisode <> invalid
        ep = m.nextEpisode
        m.video.control = "stop"
        startPlayback(ep.id, false)
    else
        Nav_pop()
    end if
end sub

' ---------- Áudio e legendas ----------

sub onAudioTracks()
    tracks = m.video.availableAudioTracks
    if m.audioChosen or not Utils_isArray(tracks) or tracks.Count() = 0 then return
    m.audioChosen = true
    m.audioIndex = 0
    for i = 0 to tracks.Count() - 1
        lang = LCase(Utils_toStr(tracks[i].Language))
        if Left(lang, 3) = "por" or Left(lang, 2) = "pt"
            m.audioIndex = i
            m.video.audioTrack = tracks[i].Track
            exit for
        end if
    end for
end sub

function audioName(t as Object, n as Integer) as String
    lang = LCase(Utils_toStr(t.Language))
    if lang <> ""
        for each a in m.audioMeta
            if a.language = lang then return a.name
        end for
    end if
    name = Utils_toStr(t.Name)
    if name <> "" then return name
    if lang <> "" then return UCase(lang)
    return "Faixa " + (n + 1).ToStr()
end function

sub applySubtitle()
    setSubtitle(m.subIndex)
end sub

sub onSubtitleTracks()
    if m.playStarted and m.subIndex >= 0 then setSubtitle(m.subIndex)
end sub

' i = posição em m.subtitles ; -1 = desligada
sub setSubtitle(i as Integer)
    m.subIndex = i
    if i < 0 or i >= m.subtitles.Count()
        m.subIndex = -1
        m.video.globalCaptionMode = "Off"
        m.video.subtitleTrack = ""
        return
    end if
    m.video.globalCaptionMode = "On"
    m.video.subtitleTrack = resolveSubtitleTrack(m.subtitles[i].url)
end sub

' O TrackName informado pela Roku pode vir com prefixo; procura o equivalente
function resolveSubtitleTrack(url as String) as String
    avail = m.video.availableSubtitleTracks
    if Utils_isArray(avail)
        for each t in avail
            if Utils_toStr(t.TrackName) = url then return url
        end for
        for each t in avail
            name = Utils_toStr(t.TrackName)
            if name <> "" and Right(name, Len(url)) = url then return name
        end for
    end if
    return url
end function

sub openTrackMenu()
    if m.item = invalid then return
    names = []
    tracks = m.video.availableAudioTracks
    if Utils_isArray(tracks)
        for i = 0 to tracks.Count() - 1
            names.Push(audioName(tracks[i], i))
        end for
    end if
    subNames = []
    for each s in m.subtitles
        n = s.name
        if s.forced then n = n + " (forçada)"
        subNames.Push(n)
    end for
    m.trackMenu.callFunc("open", { audio: names, audioIndex: m.audioIndex, subtitles: subNames, subtitleIndex: m.subIndex })
end sub

sub onTrackSelection(event as Object)
    sel = event.getData()
    if not Utils_isAA(sel) then return
    if sel.kind = "audio"
        tracks = m.video.availableAudioTracks
        idx = Utils_toInt(sel.index)
        if Utils_isArray(tracks) and idx >= 0 and idx < tracks.Count()
            m.audioIndex = idx
            m.video.audioTrack = tracks[idx].Track
        end if
    else if sel.kind = "subtitle"
        setSubtitle(Utils_toInt(sel.index))
    end if
end sub

sub onTrackMenuClosed()
    m.video.setFocus(true)
end sub

' ---------- Dica, erros e saída ----------

sub showHint()
    m.hint.visible = true
    m.hintTimer.control = "stop"
    m.hintTimer.control = "start"
end sub

' Se o carregamento demora, mostra o que está acontecendo (ajuda a diagnosticar pela TV)
sub onDiagTimer()
    if not m.loading.visible
        m.diagTimer.control = "stop"
        return
    end if
    m.diagTicks = m.diagTicks + 1
    ' Rede de segurança: proxy não respondeu em 20 s -> toca direto do servidor
    if m.diagTicks = 20 and not m.urlSet and m.prepared <> invalid
        Utils_log("proxy não ficou pronto em 20 s; tocando direto do servidor")
        playDirect()
    end if
    if m.diagTicks < 6 then return
    lines = "Carregando há " + m.diagTicks.ToStr() + " s"
    lines = lines + chr(10) + "player: " + Utils_toStr(m.video.state)
    bs = m.video.bufferingStatus
    if Utils_isAA(bs) and bs.percentage <> invalid then lines = lines + " (buffer " + Utils_toStr(bs.percentage) + "%)"
    if Utils_toStr(m.video.errorMsg) <> "" then lines = lines + " | " + Utils_toStr(m.video.errorMsg)
    if m.proxy <> invalid
        lines = lines + chr(10) + Utils_toStr(m.proxy.status)
        if Utils_toStr(m.proxy.errorText) <> "" then lines = lines + " | " + m.proxy.errorText
    else if m.prepared <> invalid
        lines = lines + chr(10) + "sem proxy (direto do servidor)"
    end if
    m.loading.text = lines
end sub

sub onHintTimer()
    m.hint.visible = false
end sub

sub showError(msg as String)
    m.loading.visible = false
    m.diagTimer.control = "stop"
    m.saveTimer.control = "stop"
    m.pingTimer.control = "stop"
    if m.lastPosition > 0 then m.retryPosition = m.lastPosition
    ' Nada pode ficar com o foco por trás da tela de erro
    m.nextOverlay.callFunc("cancelCountdown", {})
    m.trackMenu.visible = false
    stopProxy()
    m.video.control = "stop"
    m.errorView.title = "Erro na reprodução"
    m.errorView.message = msg
    m.errorView.visible = true
    m.errorView.setFocus(true)
end sub

sub onErrorAction(event as Object)
    action = event.getData()
    if action = "retry"
        startPlayback(m.currentId, false)
    else
        Nav_pop()
    end if
end sub

sub restoreFocus()
    if m.errorView.visible
        m.errorView.setFocus(true)
    else if m.trackMenu.visible
        m.trackMenu.setFocus(true)
    else if m.nextOverlay.visible
        m.nextOverlay.setFocus(true)
    else
        m.video.setFocus(true)
    end if
end sub

sub closeSession()
    m.saveTimer.control = "stop"
    m.pingTimer.control = "stop"
    m.hintTimer.control = "stop"
    m.diagTimer.control = "stop"
    m.nextOverlay.callFunc("cancelCountdown", {})
    stopProxy()
    if m.playStarted and m.item <> invalid
        Api_background("playback.stop", {
            id: m.currentId
            position: m.lastPosition
            duration: currentDuration()
            connectionId: m.connectionId
            title: displayTitle()
        })
    end if
    Api_cancelAll()
    m.video.control = "stop"
    m.video.content = invalid
    m.video.globalCaptionMode = m.prevCaptionMode
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.errorView.visible then return false
    if m.trackMenu.visible or m.nextOverlay.visible then return true
    if key = "options" or key = "up"
        openTrackMenu()
        return true
    end if
    return false
end function
