' ============================================================
' LivePlayerScreen.brs
' - Toca pelo proxy do servidor (streamFormat "hls")
' - Se o proxy falhar (erro ou 20 s sem começar), tenta a streamUrl original
'   (contorna o bug de playlists com variantes relativas -> 404)
' - Ao sair de um canal: live.close (POST /api/iptv-proxy/close-session)
' - Cima/baixo troca de canal (com 0,6 s de espera para "zapear" rápido)
' ============================================================

sub init()
    m.video = m.top.findNode("video")
    m.banner = m.top.findNode("banner")
    m.bannerInitials = m.top.findNode("bannerInitials")
    m.bannerLogo = m.top.findNode("bannerLogo")
    m.bannerName = m.top.findNode("bannerName")
    m.bannerInfo = m.top.findNode("bannerInfo")
    m.bannerNow = m.top.findNode("bannerNow")
    m.bannerNext = m.top.findNode("bannerNext")
    m.loading = m.top.findNode("loading")
    m.errorView = m.top.findNode("errorView")
    m.bannerTimer = m.top.findNode("bannerTimer")
    m.zapTimer = m.top.findNode("zapTimer")
    m.startTimer = m.top.findNode("startTimer")

    m.video.observeField("state", "onVideoState")
    m.bannerTimer.observeField("fire", "onBannerTimer")
    m.zapTimer.observeField("fire", "onZapTimer")
    m.startTimer.observeField("fire", "onStartTimeout")
    m.errorView.observeField("action", "onErrorAction")
    m.top.observeField("lifecycle", "onLifecycle")

    m.started = false
    m.channels = []
    m.index = 0
    m.headers = []
    m.guide = {}
    m.openChannelId = ""
    m.usingDirect = false
    m.playing = false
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
    if Utils_isAA(p)
        if Utils_isArray(p.channels) then m.channels = p.channels
        m.index = Utils_toInt(p.index)
    end if
    if m.channels.Count() = 0
        showError("Nenhum canal para tocar.")
        return
    end if
    if m.index < 0 or m.index >= m.channels.Count() then m.index = 0
    m.loading.text = ""
    m.loading.visible = true
    m.top.setFocus(true)
    showBanner()
    ' Cookie + guia antes de tocar
    Api_run("live.prepare", {}, "onPrepared")
end sub

sub onPrepared(event as Object)
    r = Api_take(event)
    if r.response.ok and Utils_isAA(r.response.data)
        if Utils_isArray(r.response.data.headers) then m.headers = r.response.data.headers
        if Utils_isAA(r.response.data.guide) then m.guide = r.response.data.guide
    end if
    playCurrent(false)
end sub

function currentChannel() as Object
    return m.channels[m.index]
end function

sub playCurrent(direct as Boolean)
    ch = currentChannel()
    closeOpenChannel()
    m.errorView.visible = false
    m.playing = false

    url = Utils_toStr(ch.proxyUrl)
    m.usingDirect = false
    if url = "" or direct
        url = Utils_toStr(ch.streamUrl)
        m.usingDirect = true
    end if
    if url = ""
        showError("Este canal não tem endereço de transmissão.")
        return
    end if
    Utils_log("live " + ch.title + " via " + iif(m.usingDirect, "link direto", "proxy"))

    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.streamFormat = "hls"
    content.title = ch.title
    content.live = true
    ' O cookie só vai para o nosso servidor (proxy), nunca para o site do canal
    if not m.usingDirect and m.headers.Count() > 0 then content.HttpHeaders = m.headers
    m.video.content = content
    m.video.control = "play"
    m.video.setFocus(true)
    m.openChannelId = ch.id

    m.loading.visible = true
    m.startTimer.control = "stop"
    m.startTimer.control = "start"
    showBanner()
end sub

function iif(cond as Boolean, a as String, b as String) as String
    if cond then return a
    return b
end function

' Fecha a sessão do canal anterior no servidor
sub closeOpenChannel()
    if m.openChannelId <> "" and not m.usingDirect then Api_background("live.close", { channelId: m.openChannelId })
    m.openChannelId = ""
end sub

sub onVideoState(event as Object)
    state = event.getData()
    if state = "playing"
        m.playing = true
        m.loading.visible = false
        m.startTimer.control = "stop"
    else if state = "error"
        Utils_log("live error: " + Utils_toStr(m.video.errorMsg) + " " + Utils_toStr(m.video.errorCode))
        handleFailure()
    else if state = "finished"
        ' Transmissão encerrada pela origem: tenta reconectar uma vez pelo mesmo caminho
        handleFailure()
    end if
end sub

sub onStartTimeout()
    if not m.playing then handleFailure()
end sub

sub handleFailure()
    m.startTimer.control = "stop"
    ch = currentChannel()
    if not m.usingDirect and Utils_toStr(ch.streamUrl) <> ""
        Utils_log("proxy falhou; tentando o link direto do canal")
        playCurrent(true)
        return
    end if
    m.video.control = "stop"
    showError("O canal " + ch.title + " não está disponível no momento. Tente de novo ou troque de canal (cima/baixo).")
end sub

' ---------- Troca de canal ----------

sub changeChannel(delta as Integer)
    n = m.channels.Count()
    if n <= 1 then return
    m.index = ((m.index + delta) mod n + n) mod n
    m.errorView.visible = false
    m.video.setFocus(true)
    showBanner()
    m.zapTimer.control = "stop"
    m.zapTimer.control = "start"
end sub

sub onZapTimer()
    playCurrent(false)
end sub

' ---------- Faixa com logo e nome ----------

sub showBanner()
    ch = currentChannel()
    m.bannerName.text = ch.title
    m.bannerInitials.text = initialsOf(ch.title)
    m.bannerLogo.uri = Utils_toStr(ch.logoUrl)
    info = (m.index + 1).ToStr() + " / " + m.channels.Count().ToStr()
    if Utils_toStr(ch.group) <> "" then info = info + "   •   " + ch.group
    m.bannerInfo.text = info

    n = CreateObject("roSGNode", "MediaContent")
    Content_applyGuide(n, m.guide[Utils_toStr(ch.id)])
    m.bannerNow.text = n.nowText
    m.bannerNext.text = n.nextText

    m.banner.visible = true
    m.bannerTimer.control = "stop"
    m.bannerTimer.control = "start"
end sub

sub onBannerTimer()
    m.banner.visible = false
end sub

function initialsOf(name as String) as String
    out = ""
    for each word in name.Split(" ")
        if Len(out) < 2 and word <> "" and Left(word, 1) <> "("
            out = out + UCase(Left(word, 1))
        end if
    end for
    return out
end function

' ---------- Erros e saída ----------

sub showError(msg as String)
    m.loading.visible = false
    m.errorView.title = "Canal indisponível"
    m.errorView.message = msg
    m.errorView.visible = true
    m.errorView.setFocus(true)
end sub

sub onErrorAction(event as Object)
    if event.getData() = "retry" and m.channels.Count() > 0
        playCurrent(false)
    else
        Nav_pop()
    end if
end sub

sub restoreFocus()
    if m.errorView.visible
        m.errorView.setFocus(true)
    else
        m.video.setFocus(true)
    end if
end sub

sub closeSession()
    m.bannerTimer.control = "stop"
    m.zapTimer.control = "stop"
    m.startTimer.control = "stop"
    closeOpenChannel()
    Api_cancelAll()
    m.video.control = "stop"
    m.video.content = invalid
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if key = "up" or key = "channelUp"
        changeChannel(-1)
        return true
    else if key = "down" or key = "channelDown"
        changeChannel(1)
        return true
    else if key = "OK" and not m.errorView.visible
        if m.banner.visible
            m.banner.visible = false
        else
            showBanner()
        end if
        return true
    end if
    return false
end function
