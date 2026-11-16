sub init()
    m.kbInput = m.top.findNode("kbInput")
    m.connectBtn = m.top.findNode("connectBtn")
    m.cancelBtn = m.top.findNode("cancelBtn")
    m.status = m.top.findNode("status")
    m.loading = m.top.findNode("loading")

    m.connectBtn.observeField("selected", "onConnect")
    m.cancelBtn.observeField("selected", "onCancel")
    m.top.observeField("lifecycle", "onLifecycle")

    kbW = m.kbInput.kbWidth
    kbH = m.kbInput.kbHeight
    if kbW <= 0 then kbW = 1500
    if kbH <= 0 then kbH = 520
    kbY = 190
    m.kbInput.translation = [(1920 - kbW) / 2, kbY]
    m.btnY = kbY + kbH + 40
    if m.btnY > 900 then m.btnY = 900
    m.kbInput.hint = "http://IP:PORTA"
    m.busy = false
    m.started = false
    m.canCancel = false
end sub

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        if not m.started
            m.started = true
            setup()
        end if
        m.kbInput.setFocus(true)
    else if state = "close"
        Api_cancelAll()
    end if
end sub

sub setup()
    params = m.top.params
    m.canCancel = Utils_isAA(params) and Utils_isTrue(params.canCancel)
    if m.canCancel
        m.cancelBtn.visible = true
        m.connectBtn.translation = [600, m.btnY]
        m.cancelBtn.translation = [980, m.btnY]
    else
        m.connectBtn.translation = [790, m.btnY]
    end if
    current = Storage_getServer()
    if current = "" then current = "http://"
    m.kbInput.text = current
    m.status.text = "Use o teclado na tela. A seta para baixo leva ao botão Conectar; o botão Play do controle conecta direto."
    m.status.color = "0xB3B3B3FF"
end sub

sub onConnect()
    if m.busy then return
    url = Utils_normalizeServerUrl(m.kbInput.text)
    if url = ""
        showError("Endereço inválido. Use o formato http://IP:PORTA (ex.: http://192.168.0.10:3000).")
        return
    end if
    m.kbInput.text = url
    m.busy = true
    m.loading.text = "Testando " + url + " ..."
    m.loading.visible = true
    m.status.text = ""
    m.top.setFocus(true)
    Api_run("server.probe", { url: url }, "onProbe", { url: url })
end sub

sub onProbe(event as Object)
    r = Api_take(event)
    m.busy = false
    m.loading.visible = false
    if r.response.ok
        url = r.context.url
        if url <> Storage_getServer()
            ' Outro servidor: a sessão anterior não vale mais
            Storage_clearSession()
        end if
        Storage_setServer(url)
        Storage_setServerType("gravity")
        Nav_reset("BootScreen", {})
        return
    end if
    showError(Api_errorMessage(r.response))
    m.connectBtn.setFocus(true)
end sub

sub showError(msg as String)
    m.status.text = msg
    m.status.color = "0xFF5A5FFF"
end sub

sub onCancel()
    Nav_pop()
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.busy
        ' Bloqueia navegação durante o teste (exceto Voltar)
        return key <> "back"
    end if
    if key = "play"
        onConnect()
        return true
    else if key = "down" and m.kbInput.isInFocusChain()
        m.connectBtn.setFocus(true)
        return true
    else if key = "up" and (m.connectBtn.hasFocus() or m.cancelBtn.hasFocus())
        m.kbInput.setFocus(true)
        return true
    else if key = "right" and m.connectBtn.hasFocus() and m.canCancel
        m.cancelBtn.setFocus(true)
        return true
    else if key = "left" and m.cancelBtn.hasFocus()
        m.connectBtn.setFocus(true)
        return true
    else if key = "back"
        if m.canCancel
            Nav_pop()
            return true
        end if
        return false
    end if
    return false
end function
