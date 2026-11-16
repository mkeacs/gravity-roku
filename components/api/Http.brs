' ============================================================
' Http.brs - camada HTTP de baixo nível (roUrlTransfer).
' SÓ pode ser chamada dentro de um nó Task (é síncrona).
'
' - Timeout padrão de 15 s
' - HTTP e HTTPS (common:/certs/ca-bundle.crt)
' - Envia o header Cookie salvo no registro em TODAS as requisições
' - Captura Set-Cookie de qualquer resposta (cookie jar no registro)
' ============================================================

' opts (opcional): { timeoutMs, noCookie, captureCookies }
' Retorno: { ok, status, body, json, headers, error, failureReason }
'   error = "" | "timeout" | "network"
function Http_request(method as String, url as String, body = invalid as Dynamic, opts = invalid as Dynamic) as Object
    result = { ok: false, status: 0, body: "", json: invalid, headers: [], error: "", failureReason: "" }
    if opts = invalid then opts = {}

    xfer = CreateObject("roUrlTransfer")
    port = CreateObject("roMessagePort")
    xfer.SetMessagePort(port)
    xfer.SetUrl(url)
    xfer.EnableEncodings(true)
    xfer.RetainBodyOnError(true)
    if LCase(Left(url, 8)) = "https://"
        xfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
        xfer.InitClientCertificates()
    end if
    xfer.AddHeader("Accept", "application/json")
    if not Utils_isTrue(opts.noCookie)
        cookie = Storage_getCookieHeader()
        if cookie <> "" then xfer.AddHeader("Cookie", cookie)
    end if

    timeoutMs = 15000
    if Utils_isNumber(opts.timeoutMs) then timeoutMs = opts.timeoutMs

    started = false
    if method = "GET"
        started = xfer.AsyncGetToString()
    else
        payload = ""
        if Utils_isString(body)
            payload = body
        else if body <> invalid
            payload = FormatJson(body)
        end if
        xfer.AddHeader("Content-Type", "application/json")
        xfer.SetRequest(method)
        started = xfer.AsyncPostFromString(payload)
    end if

    Utils_log(method + " " + url)
    if not started
        result.error = "network"
        result.failureReason = "request not started"
        return result
    end if

    msg = wait(timeoutMs, port)
    if msg = invalid
        xfer.AsyncCancel()
        result.error = "timeout"
        Utils_log("TIMEOUT " + url)
        return result
    end if

    if type(msg) = "roUrlEvent"
        code = msg.GetResponseCode()
        result.status = code
        if code < 0
            ' Erro do cURL (sem conexão, DNS, recusado, TLS...)
            result.error = "network"
            result.failureReason = msg.GetFailureReason()
            Utils_log("NETWORK ERROR " + code.ToStr() + " " + result.failureReason)
            return result
        end if
        headers = msg.GetResponseHeadersArray()
        if headers <> invalid then result.headers = headers
        capture = true
        if Utils_isBool(opts.captureCookies) then capture = opts.captureCookies
        if capture then Http_captureCookies(result.headers)
        s = msg.GetString()
        if s <> invalid then result.body = s
        if result.body <> ""
            first = Left(result.body.Trim(), 1)
            if first = "{" or first = "[" then result.json = ParseJson(result.body, "i")
        end if
        result.ok = (code >= 200 and code < 300)
        Utils_log("HTTP " + code.ToStr() + " " + url)
    else
        result.error = "network"
    end if
    return result
end function

' Lê todos os Set-Cookie e atualiza o cookie jar salvo.
sub Http_captureCookies(headers as Object)
    if not Utils_isArray(headers) then return
    jar = invalid
    for each h in headers
        if Utils_isAA(h)
            for each k in h
                if LCase(k) = "set-cookie"
                    parsed = Http_parseSetCookie(Utils_toStr(h[k]))
                    if parsed <> invalid
                        if jar = invalid then jar = Storage_getCookies()
                        jar = Http_jarSet(jar, parsed)
                    end if
                end if
            end for
        end if
    end for
    if jar <> invalid then Storage_setCookies(jar)
end sub

' "sid=abc; Path=/; HttpOnly" -> { name: "sid", value: "abc", remove: false }
function Http_parseSetCookie(header as String) as Dynamic
    parts = header.Split(";")
    if parts.Count() = 0 then return invalid
    pair = parts[0].Trim()
    eq = Instr(1, pair, "=")
    if eq <= 1 then return invalid
    name = Left(pair, eq - 1).Trim()
    value = Mid(pair, eq + 1).Trim()
    remove = (value = "")
    for i = 1 to parts.Count() - 1
        attr = LCase(parts[i].Trim())
        if attr = "max-age=0" or Left(attr, 9) = "max-age=-" then remove = true
        if Left(attr, 8) = "expires=" and Instr(1, attr, "1970") > 0 then remove = true
    end for
    return { name: name, value: value, remove: remove }
end function

function Http_jarSet(jar as Object, cookie as Object) as Object
    out = []
    for each c in jar
        if Utils_isAA(c) and Utils_toStr(c.n) <> cookie.name then out.Push(c)
    end for
    if not cookie.remove then out.Push({ n: cookie.name, v: cookie.value })
    return out
end function
