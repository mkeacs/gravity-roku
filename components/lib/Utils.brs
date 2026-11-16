' ============================================================
' Utils.brs - funções utilitárias puras (sem SceneGraph).
' Usável em qualquer thread (render ou Task).
' ============================================================

sub Utils_log(msg as Dynamic)
    #if DEBUG
        print "[Gravity] "; msg
    #end if
end sub

' ---------- Verificação de tipos ----------

function Utils_isString(v as Dynamic) as Boolean
    t = type(v)
    return t = "String" or t = "roString"
end function

function Utils_isNumber(v as Dynamic) as Boolean
    t = type(v)
    return t = "Integer" or t = "roInt" or t = "roInteger" or t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble" or t = "LongInteger" or t = "roLongInteger"
end function

function Utils_isFloatType(v as Dynamic) as Boolean
    t = type(v)
    return t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble"
end function

function Utils_isBool(v as Dynamic) as Boolean
    t = type(v)
    return t = "Boolean" or t = "roBoolean"
end function

function Utils_isArray(v as Dynamic) as Boolean
    return type(v) = "roArray"
end function

function Utils_isAA(v as Dynamic) as Boolean
    return type(v) = "roAssociativeArray"
end function

function Utils_isValid(v as Dynamic) as Boolean
    t = type(v)
    return t <> "Invalid" and t <> "roInvalid" and t <> "<uninitialized>"
end function

' ---------- Conversões ----------

function Utils_toStr(v as Dynamic) as String
    if Utils_isString(v) then return v
    if Utils_isNumber(v)
        if Utils_isFloatType(v)
            if v = Int(v) then return Int(v).ToStr()
            return Str(v).Trim()
        end if
        return v.ToStr()
    end if
    if Utils_isBool(v)
        if v then return "true"
        return "false"
    end if
    return ""
end function

function Utils_toInt(v as Dynamic) as Integer
    if Utils_isNumber(v) then return Int(v)
    if Utils_isString(v)
        s = v.Trim()
        if s = "" then return 0
        return Int(Val(s))
    end if
    return 0
end function

function Utils_toFloat(v as Dynamic) as Float
    if Utils_isNumber(v) then return v * 1.0
    if Utils_isString(v) then return Val(v.Trim())
    return 0.0
end function

function Utils_isTrue(v as Dynamic) as Boolean
    if Utils_isBool(v) then return v
    if Utils_isNumber(v) then return v <> 0
    if Utils_isString(v)
        s = LCase(v.Trim())
        return s = "true" or s = "1" or s = "yes"
    end if
    return false
end function

' Primeiro valor válido (string não vazia, número, bool, objeto) da lista.
function Utils_first(values as Object) as Dynamic
    for each v in values
        if Utils_isString(v)
            if v.Trim() <> "" then return v
        else if Utils_isValid(v)
            return v
        end if
    end for
    return invalid
end function

' Campos que chegam como string JSON (genres, cast, audioTracks...)
function Utils_parseJsonField(v as Dynamic) as Dynamic
    if Utils_isString(v)
        s = v.Trim()
        if s = "" then return invalid
        return ParseJson(s, "i")
    end if
    return v
end function

' ---------- Formatação ----------

' "7.456" -> "7.5" ; vazio/0 -> ""
function Utils_formatRating(v as Dynamic) as String
    f = Utils_toFloat(v)
    if f <= 0 then return ""
    tenths = Int(f * 10 + 0.5)
    return (tenths \ 10).ToStr() + "." + (tenths mod 10).ToStr()
end function

function Utils_pad2(n as Integer) as String
    s = n.ToStr()
    if Len(s) < 2 then s = "0" + s
    return s
end function

' 6720 -> "1h 52min" ; 2700 -> "45min"
function Utils_formatDuration(seconds as Integer) as String
    if seconds <= 0 then return ""
    h = seconds \ 3600
    mins = (seconds mod 3600) \ 60
    if h > 0
        if mins > 0 then return h.ToStr() + "h " + mins.ToStr() + "min"
        return h.ToStr() + "h"
    end if
    if mins = 0 then mins = 1
    return mins.ToStr() + "min"
end function

' 754 -> "12:34" ; 3754 -> "1:02:34"
function Utils_formatClock(seconds as Integer) as String
    if seconds < 0 then seconds = 0
    h = seconds \ 3600
    mins = (seconds mod 3600) \ 60
    s = seconds mod 60
    if h > 0 then return h.ToStr() + ":" + Utils_pad2(mins) + ":" + Utils_pad2(s)
    return Utils_pad2(mins) + ":" + Utils_pad2(s)
end function

' ---------- URLs ----------

function Utils_urlEncode(s as String) as String
    return s.EncodeUriComponent()
end function

' Normaliza o endereço digitado. Retorna "" se inválido.
function Utils_normalizeServerUrl(input as String) as String
    s = input.Trim()
    if s = "" then return ""
    s = s.Replace(" ", "")
    lower = LCase(s)
    if Left(lower, 7) <> "http://" and Left(lower, 8) <> "https://" then s = "http://" + s
    while Len(s) > 0 and Right(s, 1) = "/"
        s = Left(s, Len(s) - 1)
    end while
    re = CreateObject("roRegex", "^https?://[^/\s:]+(:[0-9]{1,5})?(/\S*)?$", "i")
    if not re.IsMatch(s) then return ""
    return s
end function

' Junta base + caminho relativo; URLs absolutas passam direto.
function Utils_joinUrl(base as String, path as Dynamic) as String
    if not Utils_isString(path) then return ""
    p = path.Trim()
    if p = "" then return ""
    lower = LCase(p)
    if Left(lower, 7) = "http://" or Left(lower, 8) = "https://" then return p
    if Left(p, 2) = "//" then return "http:" + p
    if Left(p, 1) <> "/" then p = "/" + p
    return base + p
end function

' ---------- Tempo / ids ----------

function Utils_nowSeconds() as Integer
    return CreateObject("roDateTime").AsSeconds()
end function

function Utils_nowMsString() as String
    dt = CreateObject("roDateTime")
    ms = dt.GetMilliseconds().ToStr()
    while Len(ms) < 3
        ms = "0" + ms
    end while
    return dt.AsSeconds().ToStr() + ms
end function

function Utils_randomToken(length as Integer) as String
    chars = "abcdefghijklmnopqrstuvwxyz0123456789"
    out = ""
    for i = 1 to length
        out = out + Mid(chars, Rnd(Len(chars)), 1)
    end for
    return out
end function
