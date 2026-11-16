sub init()
    m.serverValue = m.top.findNode("serverValue")
    m.userValue = m.top.findNode("userValue")
    m.serverBtn = m.top.findNode("serverBtn")
    m.userBtn = m.top.findNode("userBtn")
    m.backBtn = m.top.findNode("backBtn")
    m.version = m.top.findNode("version")
    m.loading = m.top.findNode("loading")

    m.buttons = [m.serverBtn, m.userBtn, m.backBtn]
    m.focusIndex = 0
    m.busy = false

    m.serverBtn.observeField("selected", "onChangeServer")
    m.userBtn.observeField("selected", "onChangeUser")
    m.backBtn.observeField("selected", "onBack")
    m.top.observeField("lifecycle", "onLifecycle")

    info = CreateObject("roAppInfo")
    dev = CreateObject("roDeviceInfo")
    m.version.text = "Gravity para Roku v" + info.GetVersion() + "   •   " + dev.GetModelDisplayName() + "   •   Roku OS " + osVersion(dev)
end sub

function osVersion(dev as Object) as String
    v = dev.GetOSVersion()
    if Utils_isAA(v) then return Utils_toStr(v.major) + "." + Utils_toStr(v.minor) + "." + Utils_toStr(v.revision)
    return ""
end function

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        refresh()
        m.buttons[m.focusIndex].setFocus(true)
    else if state = "close"
        Api_cancelAll()
    end if
end sub

sub refresh()
    server = Storage_getServer()
    if server = "" then server = "(não configurado)"
    m.serverValue.text = server
    user = Storage_getUser()
    if user = invalid
        m.userValue.text = "(ninguém conectado)"
        m.userBtn.text = "Entrar"
    else
        m.userValue.text = user.name
        m.userBtn.text = "Trocar usuário (sair)"
    end if
end sub

sub onChangeServer()
    Nav_push("ServerScreen", { canCancel: true })
end sub

sub onChangeUser()
    if m.busy then return
    if Storage_getServer() = ""
        Nav_reset("ServerScreen", {})
        return
    end if
    if Storage_getUser() = invalid
        Nav_reset("LoginScreen", {})
        return
    end if
    m.busy = true
    m.loading.text = "Saindo..."
    m.loading.visible = true
    m.top.setFocus(true)
    Api_run("auth.logout", {}, "onLogout")
end sub

sub onLogout(event as Object)
    Api_take(event)
    m.busy = false
    m.loading.visible = false
    ' Mesmo se o servidor falhar, a sessão local é descartada
    Storage_clearSession()
    Nav_reset("LoginScreen", {})
end sub

sub onBack()
    Nav_pop()
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.busy then return key <> "back"
    if key = "down" and m.focusIndex < m.buttons.Count() - 1
        m.focusIndex = m.focusIndex + 1
        m.buttons[m.focusIndex].setFocus(true)
        return true
    else if key = "up" and m.focusIndex > 0
        m.focusIndex = m.focusIndex - 1
        m.buttons[m.focusIndex].setFocus(true)
        return true
    end if
    return false
end function
