sub init()
    m.serverLabel = m.top.findNode("serverLabel")
    m.userField = m.top.findNode("userField")
    m.passField = m.top.findNode("passField")
    m.loginBtn = m.top.findNode("loginBtn")
    m.serverBtn = m.top.findNode("serverBtn")
    m.message = m.top.findNode("message")
    m.loading = m.top.findNode("loading")
    m.keyboard = m.top.findNode("keyboard")

    m.focusables = [m.userField, m.passField, m.loginBtn, m.serverBtn]
    m.focusIndex = 0
    m.editing = ""
    m.busy = false
    m.started = false

    m.userField.observeField("selected", "onEditUser")
    m.passField.observeField("selected", "onEditPass")
    m.loginBtn.observeField("selected", "onLogin")
    m.serverBtn.observeField("selected", "onChangeServer")
    m.keyboard.observeField("result", "onKeyboardResult")
    m.top.observeField("lifecycle", "onLifecycle")
end sub

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        if not m.started
            m.started = true
            m.serverLabel.text = "Servidor: " + Storage_getServer()
            params = m.top.params
            if Utils_isAA(params) and Utils_isString(params.message) then m.message.text = params.message
        end if
        restoreFocus()
    else if state = "close"
        Api_cancelAll()
    end if
end sub

sub restoreFocus()
    if m.keyboard.visible
        m.keyboard.findNode("kbInput").setFocus(true)
    else
        focusAt(m.focusIndex)
    end if
end sub

sub focusAt(i as Integer)
    if i < 0 then i = 0
    if i > m.focusables.Count() - 1 then i = m.focusables.Count() - 1
    m.focusIndex = i
    m.focusables[i].setFocus(true)
end sub

sub onEditUser()
    m.editing = "user"
    m.keyboard.callFunc("open", { title: "Usuário", text: m.userField.value, secure: false })
end sub

sub onEditPass()
    m.editing = "pass"
    m.keyboard.callFunc("open", { title: "Senha", text: m.passField.value, secure: true })
end sub

sub onKeyboardResult(event as Object)
    res = event.getData()
    if res.action = "ok"
        if m.editing = "user"
            m.userField.value = res.text.Trim()
            focusAt(1)
        else
            m.passField.value = res.text
            focusAt(2)
        end if
    else
        restoreFocus()
    end if
    m.editing = ""
end sub

sub onLogin()
    if m.busy then return
    username = m.userField.value.Trim()
    password = m.passField.value
    if username = ""
        m.message.text = "Informe o usuário."
        focusAt(0)
        return
    end if
    if password = ""
        m.message.text = "Informe a senha."
        focusAt(1)
        return
    end if
    m.busy = true
    m.message.text = ""
    m.loading.text = "Entrando..."
    m.loading.visible = true
    m.top.setFocus(true)
    Api_run("auth.login", { username: username, password: password }, "onLoginResult")
end sub

sub onLoginResult(event as Object)
    r = Api_take(event)
    m.busy = false
    m.loading.visible = false
    if r.response.ok and Utils_isAA(r.response.data) and Utils_isAA(r.response.data.user)
        Storage_setUser(r.response.data.user)
        Nav_reset("HomeScreen", {})
        return
    end if
    m.message.text = Api_errorMessage(r.response)
    if Api_errorCode(r.response) = "auth" or Api_errorCode(r.response) = "forbidden"
        m.passField.value = ""
        focusAt(1)
    else
        focusAt(2)
    end if
end sub

sub onChangeServer()
    Nav_push("ServerScreen", { canCancel: true })
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.busy then return key <> "back"
    if m.keyboard.visible then return true
    if key = "down"
        focusAt(m.focusIndex + 1)
        return true
    else if key = "up"
        focusAt(m.focusIndex - 1)
        return true
    end if
    return false
end function
