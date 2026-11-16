' ============================================================
' Storage.brs - persistência no registro da Roku (roRegistrySection)
' Funciona em qualquer thread. Limite total do registro: 16 KB.
'
' Seção "gravity":
'   server      endereço base (ex.: http://192.168.0.10:3000)
'   serverType  tipo do adaptador (padrão "gravity")
'   cookies     JSON [{n, v}] com os cookies de sessão
'   userId      id do usuário logado (auth.me)
'   userName    nome do usuário
' Seção "gravity_history":
'   h_<userId>  JSON com os últimos 20 vídeos tocados (Continuar assistindo)
' ============================================================

function Storage_section() as Object
    return CreateObject("roRegistrySection", "gravity")
end function

function Storage_read(key as String, fallback = "" as String) as String
    sec = Storage_section()
    if sec.Exists(key) then return sec.Read(key)
    return fallback
end function

sub Storage_write(key as String, value as String)
    sec = Storage_section()
    sec.Write(key, value)
    sec.Flush()
end sub

sub Storage_remove(key as String)
    sec = Storage_section()
    if sec.Exists(key)
        sec.Delete(key)
        sec.Flush()
    end if
end sub

' ---------- Servidor ----------

function Storage_getServer() as String
    return Storage_read("server")
end function

sub Storage_setServer(url as String)
    Storage_write("server", url)
end sub

function Storage_getServerType() as String
    return Storage_read("serverType", "gravity")
end function

sub Storage_setServerType(t as String)
    Storage_write("serverType", t)
end sub

' ---------- Cookies de sessão ----------

function Storage_getCookies() as Object
    raw = Storage_read("cookies")
    if raw = "" then return []
    arr = ParseJson(raw)
    if type(arr) <> "roArray" then return []
    return arr
end function

sub Storage_setCookies(cookies as Object)
    if cookies.Count() = 0
        Storage_remove("cookies")
    else
        Storage_write("cookies", FormatJson(cookies))
    end if
end sub

' Valor pronto para o header "Cookie" (ex.: "sid=abc; other=1")
function Storage_getCookieHeader() as String
    parts = []
    for each c in Storage_getCookies()
        if Utils_isAA(c) then parts.Push(Utils_toStr(c.n) + "=" + Utils_toStr(c.v))
    end for
    return parts.Join("; ")
end function

' ---------- Usuário ----------

function Storage_getUser() as Dynamic
    id = Storage_read("userId")
    if id = "" then return invalid
    return { id: id, name: Storage_read("userName") }
end function

sub Storage_setUser(user as Object)
    Storage_write("userId", Utils_toStr(user.id))
    Storage_write("userName", Utils_toStr(user.name))
end sub

sub Storage_clearSession()
    Storage_remove("cookies")
    Storage_remove("userId")
    Storage_remove("userName")
end sub

' ---------- Histórico local (Continuar assistindo) ----------
' Entrada: { id, kind, title, poster, seriesId, subtitle }
' O pôster é guardado relativo à base para economizar espaço.

function History_section() as Object
    return CreateObject("roRegistrySection", "gravity_history")
end function

function History_list(userId as String) as Object
    if userId = "" then return []
    sec = History_section()
    key = "h_" + userId
    if not sec.Exists(key) then return []
    arr = ParseJson(sec.Read(key))
    if type(arr) <> "roArray" then return []
    base = Storage_getServer()
    for each e in arr
        if Utils_isAA(e) then e.poster = Utils_joinUrl(base, e.poster)
    end for
    return arr
end function

sub History_add(userId as String, entry as Object)
    if userId = "" then return
    base = Storage_getServer()
    poster = Utils_toStr(entry.poster)
    if base <> "" and Left(poster, Len(base)) = base then poster = Mid(poster, Len(base) + 1)
    title = Utils_toStr(entry.title)
    if Len(title) > 70 then title = Left(title, 70)
    subtitle = Utils_toStr(entry.subtitle)
    if Len(subtitle) > 70 then subtitle = Left(subtitle, 70)
    compact = {
        id: Utils_toStr(entry.id)
        kind: Utils_toStr(entry.kind)
        title: title
        poster: poster
        seriesId: Utils_toStr(entry.seriesId)
        season: Utils_toInt(entry.season)
        episode: Utils_toInt(entry.episode)
        subtitle: subtitle
    }
    list = [compact]
    for each e in History_list(userId)
        ' Mesmo vídeo, ou outro episódio da mesma série: fica só o mais recente
        keep = false
        if Utils_isAA(e) and list.Count() < 20
            sameSeries = compact.seriesId <> "" and Utils_toStr(e.seriesId) = compact.seriesId
            keep = Utils_toStr(e.id) <> compact.id and not sameSeries
        end if
        if keep
            p = Utils_toStr(e.poster)
            if base <> "" and Left(p, Len(base)) = base then e.poster = Mid(p, Len(base) + 1)
            list.Push(e)
        end if
    end for
    History_save(userId, list)
end sub

sub History_remove(userId as String, videoId as String)
    base = Storage_getServer()
    list = []
    for each e in History_list(userId)
        if Utils_isAA(e) and Utils_toStr(e.id) <> videoId
            p = Utils_toStr(e.poster)
            if base <> "" and Left(p, Len(base)) = base then e.poster = Mid(p, Len(base) + 1)
            list.Push(e)
        end if
    end for
    History_save(userId, list)
end sub

sub History_save(userId as String, list as Object)
    sec = History_section()
    key = "h_" + userId
    ok = sec.Write(key, FormatJson(list))
    if not ok and list.Count() > 10
        ' Registro cheio: guarda só os 10 mais recentes
        smaller = []
        for i = 0 to 9
            smaller.Push(list[i])
        end for
        sec.Write(key, FormatJson(smaller))
    end if
    sec.Flush()
end sub
