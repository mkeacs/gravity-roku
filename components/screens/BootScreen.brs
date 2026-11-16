sub init()
    m.loading = m.top.findNode("loading")
    m.errorView = m.top.findNode("errorView")
    m.errorView.observeField("action", "onErrorAction")
    m.top.observeField("lifecycle", "onLifecycle")
    m.started = false
end sub

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        if not m.started
            m.started = true
            start()
        else if m.errorView.visible
            ' Voltando das Configurações: tenta de novo com o endereço atual
            start()
        else
            m.top.setFocus(true)
        end if
    else if state = "close"
        Api_cancelAll()
    end if
end sub

sub start()
    m.errorView.visible = false
    m.loading.visible = true
    m.top.setFocus(true)

    server = Storage_getServer()
    if server = ""
        Nav_reset("ServerScreen", {})
        return
    end if
    ' Reavalia a cada abertura se o servidor tem watchProgress.listInProgress
    Storage_remove("cap_listInProgress")
    m.loading.text = "Conectando a " + server
    Api_run("auth.me", {}, "onMe")
end sub

sub onMe(event as Object)
    r = Api_take(event)
    resp = r.response
    m.loading.visible = false
    if resp.ok
        user = invalid
        if Utils_isAA(resp.data) then user = resp.data.user
        if Utils_isAA(user)
            Storage_setUser(user)
            Nav_reset("HomeScreen", {})
        else
            Storage_clearSession()
            Nav_reset("LoginScreen", {})
        end if
        return
    end if

    if Api_errorCode(resp) = "auth"
        Storage_clearSession()
        Nav_reset("LoginScreen", {})
        return
    end if

    m.errorView.title = "Servidor indisponível"
    m.errorView.message = Api_errorMessage(resp) + chr(10) + Storage_getServer()
    m.errorView.visible = true
    m.errorView.setFocus(true)
end sub

sub onErrorAction(event as Object)
    action = event.getData()
    if action = "retry"
        start()
    else if action = "settings"
        Nav_push("SettingsScreen", {})
    end if
end sub
