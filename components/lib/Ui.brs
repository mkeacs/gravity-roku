' ============================================================
' Ui.brs - utilitários para componentes (render thread).
' Requer Utils.brs no mesmo componente.
' ============================================================

' ---------- Chamadas à API (cada uma em um ApiTask) ----------

' Dispara uma operação; o callback recebe o evento do campo "response".
' Dentro do callback use Api_take(event) -> { response, context }.
function Api_run(op as String, params as Dynamic, callback as String, context = invalid as Dynamic) as Object
    if m.apiTasks = invalid then m.apiTasks = {}
    if m.apiSeq = invalid then m.apiSeq = 0
    m.apiSeq = m.apiSeq + 1
    if params = invalid then params = {}

    task = CreateObject("roSGNode", "ApiTask")
    key = "t" + m.apiSeq.ToStr()
    task.id = key
    task.request = { op: op, params: params }
    if context <> invalid then task.context = context
    task.observeField("response", callback)
    m.apiTasks[key] = task
    task.control = "RUN"
    return task
end function

function Api_take(event as Object) as Object
    task = event.getRoSGNode()
    resp = event.getData()
    ctx = task.context
    task.unobserveField("response")
    if m.apiTasks <> invalid then m.apiTasks.Delete(task.id)
    if not Utils_isAA(resp) then resp = { ok: false, data: invalid, error: { code: "bad_response", message: "Resposta inválida.", status: 0 } }
    return { response: resp, context: ctx }
end function

' Cancela/ignora todas as tarefas pendentes do componente (ao fechar a tela)
sub Api_cancelAll()
    if m.apiTasks = invalid then return
    for each key in m.apiTasks
        t = m.apiTasks[key]
        t.unobserveField("response")
        t.control = "STOP"
    end for
    m.apiTasks = {}
end sub

' Dispara sem callback e sem ser cancelada ao fechar a tela (roda na cena).
sub Api_background(op as String, params as Object)
    m.top.getScene().callFunc("runBackground", { op: op, params: params })
end sub

function Api_errorMessage(resp as Object) as String
    if Utils_isAA(resp) and Utils_isAA(resp.error)
        msg = Utils_toStr(resp.error.message)
        if msg <> "" then return msg
    end if
    return "Ocorreu um erro inesperado."
end function

function Api_errorCode(resp as Object) as String
    if Utils_isAA(resp) and Utils_isAA(resp.error) then return Utils_toStr(resp.error.code)
    return ""
end function

' ---------- Navegação ----------

sub Nav_push(screenName as String, params = invalid as Dynamic)
    if params = invalid then params = {}
    m.global.nav = { action: "push", screen: screenName, params: params }
end sub

sub Nav_reset(screenName as String, params = invalid as Dynamic)
    if params = invalid then params = {}
    m.global.nav = { action: "reset", screen: screenName, params: params }
end sub

sub Nav_pop()
    m.global.nav = { action: "pop" }
end sub

sub Ui_toast(message as String)
    m.global.toast = message
end sub

' ---------- Fontes ----------

function Ui_font(size as Integer, bold = false as Boolean) as Object
    f = CreateObject("roSGNode", "Font")
    if bold
        f.uri = "font:BoldSystemFontFile"
    else
        f.uri = "font:SystemFontFile"
    end if
    f.size = size
    return f
end function

function Ui_kindLabel(kind as String) as String
    if kind = "series" then return "SÉRIE"
    if kind = "novela" then return "NOVELA"
    if kind = "episode" then return "EPISÓDIO"
    if kind = "channel" then return "AO VIVO"
    return "FILME"
end function
