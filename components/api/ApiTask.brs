' ============================================================
' ApiTask.brs - executa uma operação do ApiClient fora da render thread.
' ============================================================

sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    req = m.top.request
    op = Utils_toStr(req.op)
    resp = invalid
    try
        resp = ApiClient_execute(req)
    catch e
        Utils_log("ERRO na operação " + op + ": " + Utils_toStr(e.message))
        resp = ApiClient_error("bad_response", "Falha ao processar a resposta do servidor.")
    end try

    ' 401 em qualquer operação (exceto login/teste/logout) -> volta ao login
    if not resp.ok and resp.error <> invalid and resp.error.code = "auth"
        if op <> "auth.login" and op <> "auth.logout" and op <> "server.probe" and op <> "auth.me"
            m.global.authExpired = true
        end if
    end if
    m.top.response = resp
end sub
