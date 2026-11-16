' ============================================================
' MainScene.brs - roteador de telas (pilha), toast e saída do app.
'
' Ciclo de vida das telas (campo "lifecycle" de BaseScreen):
'   "show"  ao entrar na tela ou voltar para ela (a tela define o foco)
'   "hide"  quando outra tela é empilhada por cima
'   "close" antes de ser removida (cancelar tarefas, timers, liberar conteúdo)
' ============================================================

sub init()
    m.screens = m.top.findNode("screens")
    m.toast = m.top.findNode("toast")
    m.toastBg = m.top.findNode("toastBg")
    m.toastLabel = m.top.findNode("toastLabel")
    m.toastTimer = m.top.findNode("toastTimer")
    m.toastIn = m.top.findNode("toastIn")
    m.toastOut = m.top.findNode("toastOut")
    m.toastTimer.observeField("fire", "onToastTimer")
    m.toastOut.observeField("state", "onToastOutState")

    m.stack = []

    ' Telas registradas no roteador. Outros nomes mostram um aviso.
    m.available = {
        BootScreen: true
        ServerScreen: true
        LoginScreen: true
        HomeScreen: true
        SettingsScreen: true
        CatalogScreen: true
        CategoriesScreen: true
        MovieDetailsScreen: true
        SeriesDetailsScreen: true
        PlayerScreen: true
        LiveTvScreen: true
        LivePlayerScreen: true
        SearchScreen: true
    }
    m.bgTasks = {}
    m.bgSeq = 0

    m.global.observeField("nav", "onNavRequest")
    m.global.observeField("toast", "onToastRequest")
    m.global.observeField("authExpired", "onAuthExpired")

    navigate({ action: "reset", screen: "BootScreen", params: {} })
end sub

' ---------- Navegação ----------

sub onNavRequest(event as Object)
    req = event.getData()
    if Utils_isAA(req) then navigate(req)
end sub

sub navigate(req as Object)
    action = Utils_toStr(req.action)
    if action = "push"
        pushScreen(Utils_toStr(req.screen), req.params)
    else if action = "reset"
        if not m.available.DoesExist(Utils_toStr(req.screen))
            showToast("Esta tela não está disponível nesta versão.")
            return
        end if
        while m.stack.Count() > 0
            closeTop()
        end while
        pushScreen(Utils_toStr(req.screen), req.params)
    else if action = "pop"
        popScreen()
    else if action = "exit"
        confirmExit()
    end if
end sub

sub pushScreen(name as String, params as Dynamic)
    if not m.available.DoesExist(name)
        showToast("Esta tela não está disponível nesta versão.")
        return
    end if
    screen = CreateObject("roSGNode", name)
    if screen = invalid
        showToast("Não foi possível abrir a tela " + name + ".")
        return
    end if
    if Utils_isAA(params) then screen.params = params
    if m.stack.Count() > 0
        top = m.stack.Peek()
        top.lifecycle = "hide"
        top.visible = false
    end if
    m.screens.appendChild(screen)
    m.stack.Push(screen)
    screen.lifecycle = "show"
end sub

sub closeTop()
    top = m.stack.Pop()
    if top = invalid then return
    top.lifecycle = "close"
    m.screens.removeChild(top)
end sub

sub popScreen()
    if m.stack.Count() <= 1
        confirmExit()
        return
    end if
    closeTop()
    prev = m.stack.Peek()
    prev.visible = true
    prev.lifecycle = "show"
end sub

function topScreen() as Dynamic
    if m.stack.Count() = 0 then return invalid
    return m.stack.Peek()
end function

' ---------- Tarefas em segundo plano ----------
' Chamadas que não podem ser canceladas quando a tela fecha
' (ex.: salvar o progresso final ao sair do player).

function runBackground(request as Object) as Boolean
    m.bgSeq = m.bgSeq + 1
    task = CreateObject("roSGNode", "ApiTask")
    task.id = "bg" + m.bgSeq.ToStr()
    task.request = request
    task.observeField("response", "onBackgroundDone")
    m.bgTasks[task.id] = task
    task.control = "RUN"
    return true
end function

sub onBackgroundDone(event as Object)
    task = event.getRoSGNode()
    task.unobserveField("response")
    m.bgTasks.Delete(task.id)
end sub

' ---------- Sessão expirada ----------

sub onAuthExpired()
    top = topScreen()
    if top <> invalid and top.subtype() = "LoginScreen" then return
    Storage_clearSession()
    navigate({ action: "reset", screen: "LoginScreen", params: { message: "Sua sessão expirou. Entre novamente." } })
end sub

' ---------- Toast ----------

sub onToastRequest(event as Object)
    msg = event.getData()
    if Utils_isString(msg) and msg <> "" then showToast(msg)
end sub

sub showToast(msg as String)
    m.toastLabel.width = 0
    m.toastLabel.text = msg
    w = m.toastLabel.boundingRect().width + 60
    if w > 1600 then w = 1600
    m.toastLabel.width = w - 50
    m.toastBg.width = w
    m.toast.translation = [(1920 - w) / 2, 960]
    m.toastOut.control = "stop"
    m.toast.visible = true
    m.toastIn.control = "start"
    m.toastTimer.control = "stop"
    m.toastTimer.control = "start"
end sub

sub onToastTimer()
    m.toastOut.control = "start"
end sub

sub onToastOutState()
    if m.toastOut.state = "stopped" and m.toast.opacity < 0.05 then m.toast.visible = false
end sub

' ---------- Saída ----------

sub confirmExit()
    m.focusBeforeDialog = focusedLeaf()
    dlg = CreateObject("roSGNode", "StandardMessageDialog")
    if dlg <> invalid
        dlg.message = ["Deseja sair do Gravity?"]
    else
        dlg = CreateObject("roSGNode", "Dialog")
        dlg.message = "Deseja sair do Gravity?"
    end if
    dlg.title = "Sair"
    dlg.buttons = ["Sair", "Cancelar"]
    dlg.observeField("buttonSelected", "onExitButton")
    dlg.observeField("wasClosed", "onExitClosed")
    m.top.dialog = dlg
end sub

sub onExitButton(event as Object)
    idx = event.getData()
    dlg = event.getRoSGNode()
    if idx = 0
        m.top.exitApp = true
    else
        dlg.close = true
    end if
end sub

sub onExitClosed()
    if m.focusBeforeDialog <> invalid then m.focusBeforeDialog.setFocus(true)
    m.focusBeforeDialog = invalid
end sub

' Nó que realmente tem o foco (para restaurar depois de um diálogo)
function focusedLeaf() as Dynamic
    n = m.top
    guard = 0
    while guard < 50
        c = n.focusedChild
        if c = invalid or c.isSameNode(n) then exit while
        n = c
        guard = guard + 1
    end while
    if n.isSameNode(m.top) then return invalid
    return n
end function

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if key = "back"
        popScreen()
        return true
    end if
    return false
end function
