' ============================================================
' StreamProxy.brs - servidor HTTP local para o player de vídeo.
'
' O player pede "Range: bytes=N-" (ou nada) ao proxy; o proxy responde com
' o trecho inteiro, buscando no servidor blocos de 1 MB alinhados com Range
' fechado (o servidor corta respostas abertas em 20 MB).
'
' - Cache dos últimos blocos: o player relê o índice (moov) várias vezes e
'   abre conexões novas ao avançar; blocos repetidos não voltam ao servidor.
' - Leitura antecipada só para a conexão que está de fato tocando.
' - A consulta inicial já traz o bloco 0 (o player sempre começa por ele).
' Offsets usam LongInteger: há arquivos maiores que 2 GB.
' ============================================================

sub init()
    m.top.functionName = "runProxy"
end sub

function Proxy_blockSize() as Integer
    return 1048576   ' 1 MB
end function

function Proxy_cacheMax() as Integer
    return 10        ' blocos em memória (~10 MB)
end function

function Proxy_readAhead() as Integer
    return 3         ' blocos buscados à frente da conexão que está tocando
end function

function Proxy_maxFetches() as Integer
    return 4         ' pedidos simultâneos ao servidor
end function

sub runProxy()
    m.port = CreateObject("roMessagePort")
    m.top.observeField("quit", m.port)
    m.conns = {}
    m.seq = 0
    m.fs = CreateObject("roFileSystem")
    m.cache = {}         ' "índice do bloco" -> roByteArray
    m.cacheOrder = []    ' índices, do mais antigo ao mais recente
    m.fetches = {}       ' "índice do bloco" -> { xfer, id, path, clock }
    m.fetchFails = {}
    m.upHeaders = {}
    if Utils_isArray(m.top.headers)
        for each h in m.top.headers
            p = Instr(1, h, ":")
            if p > 1 then m.upHeaders[Left(h, p - 1).Trim()] = Mid(h, p + 1).Trim()
        end for
    end if
    m.url = m.top.upstreamUrl
    m.st = { acc: 0, req: 0, sent: 0&, err: "", last: "", up: 0, hit: 0 }
    m.statClock = CreateObject("roTimespan")

    ' 1) Tamanho total do arquivo + bloco 0
    m.top.status = "proxy: consultando o vídeo no servidor..."
    m.total = Proxy_probe()
    if m.total <= 0
        Proxy_fail("Não foi possível ler o tamanho do vídeo no servidor.")
        return
    end if
    m.lastBlock = Proxy_blockOf(m.total - 1)

    ' 2) Escuta em 127.0.0.1
    m.listen = invalid
    for portNum = 8891 to 8899
        sock = CreateObject("roStreamSocket")
        addr = CreateObject("roSocketAddress")
        addr.SetAddress("127.0.0.1:" + portNum.ToStr())
        sock.SetReuseAddr(true)
        sock.SetAddress(addr)
        sock.SetMessagePort(m.port)
        sock.NotifyReadable(true)
        if sock.Listen(8)
            m.listen = sock
            m.top.localUrl = "http://127.0.0.1:" + portNum.ToStr() + "/stream.mp4"
            exit for
        end if
        sock.Close()
    end for
    if m.listen = invalid
        Proxy_fail("Não foi possível abrir a porta local do player.")
        return
    end if
    Utils_log("proxy: pronto em " + m.top.localUrl + " (arquivo de " + m.total.ToStr() + " bytes)")
    m.top.status = "proxy: pronto, esperando o player (arquivo de " + Str(Int(m.total / 1048576#)).Trim() + " MB)"
    m.top.proxyState = "ready"

    ' 3) Laço principal
    waitMs = 200
    while true
        msg = wait(waitMs, m.port)
        t = type(msg)
        if t = "roSGNodeEvent"
            if msg.getField() = "quit" then exit while
        else if t = "roSocketEvent"
            Proxy_onSocket(msg.GetSocketID())
        else if t = "roUrlEvent"
            Proxy_onUrl(msg)
        end if

        sent = 0
        pending = false
        for each key in m.conns.Keys()
            c = m.conns[key]
            if c <> invalid and c.phase = "body"
                Proxy_feed(c)
                if m.conns.DoesExist(key) then sent = sent + Proxy_pump(c)
                if m.conns.DoesExist(key) and c.queue.Count() > 0 then pending = true
            end if
        end for
        Proxy_checkTimeouts()
        if sent > 0 then m.st.sent = m.st.sent + sent
        if m.statClock.TotalMilliseconds() >= 1000
            m.statClock.Mark()
            Proxy_publish()
        end if

        if sent > 0
            waitMs = 1
        else if pending
            waitMs = 5
        else
            waitMs = 200
        end if
    end while

    for each key in m.conns.Keys()
        Proxy_close(m.conns[key], "fim")
    end for
    for each key in m.fetches
        f = m.fetches[key]
        f.xfer.AsyncCancel()
        m.fs.Delete(f.path)
    end for
    m.fetches = {}
    m.cache = {}
    m.listen.Close()
    Utils_log("proxy: encerrado (" + m.st.up.ToStr() + " blocos do servidor, " + m.st.hit.ToStr() + " do cache)")
end sub

sub Proxy_publish()
    mb = (m.st.sent / 1048576#)
    txt = "proxy: " + m.st.acc.ToStr() + " conexões, " + m.st.req.ToStr() + " pedidos, "
    txt = txt + Str(Int(mb * 10) / 10).Trim() + " MB enviados"
    if m.st.last <> "" then txt = txt + " | último: " + m.st.last
    if m.st.err <> "" then txt = txt + " | erro: " + m.st.err
    m.top.status = txt
end sub

sub Proxy_fail(msg as String)
    Utils_log("proxy: " + msg)
    m.top.errorText = msg
    m.top.proxyState = "failed"
end sub

' ---------- Números ----------

function Proxy_parseLong(s as String) as LongInteger
    n = 0&
    s = s.Trim()
    for i = 1 to Len(s)
        ch = Asc(Mid(s, i, 1))
        if ch < 48 or ch > 57 then exit for
        n = n * 10& + (ch - 48)
    end for
    return n
end function

' LongInteger pequeno -> Integer
function Proxy_int(v as Dynamic) as Integer
    return v.ToStr().ToInt()
end function

function Proxy_blockOf(posAt as LongInteger) as Integer
    return Int(posAt / 1048576#)
end function

function Proxy_blockStart(b as Integer) as LongInteger
    return b * 1048576&
end function

' ---------- Servidor ----------

function Proxy_newTransfer() as Object
    x = CreateObject("roUrlTransfer")
    x.SetUrl(m.url)
    if LCase(Left(m.url, 6)) = "https:"
        x.SetCertificatesFile("common:/certs/ca-bundle.crt")
        x.InitClientCertificates()
    end if
    for each k in m.upHeaders
        x.AddHeader(k, m.upHeaders[k])
    end for
    x.SetMessagePort(m.port)
    return x
end function

function Proxy_tmpFile() as String
    m.seq = m.seq + 1
    return "tmp:/gravity_chunk_" + m.seq.ToStr() + ".bin"
end function

' Pede o bloco 0 e lê o total em "Content-Range: bytes 0-N/TOTAL".
function Proxy_probe() as LongInteger
    x = Proxy_newTransfer()
    x.AddHeader("Range", "bytes=0-" + (Proxy_blockSize() - 1).ToStr())
    path = Proxy_tmpFile()
    if not x.AsyncGetToFile(path) then return 0&
    clock = CreateObject("roTimespan")
    while clock.TotalMilliseconds() < 15000
        msg = wait(500, m.port)
        if type(msg) = "roUrlEvent" and msg.GetInt() = 1
            code = msg.GetResponseCode()
            if code <> 206 and code <> 200
                m.fs.Delete(path)
                Utils_log("proxy: servidor respondeu " + code.ToStr() + " " + msg.GetFailureReason())
                return 0&
            end if
            hdrs = msg.GetResponseHeaders()
            total = 0&
            cr = Utils_toStr(hdrs["content-range"])
            slash = Instr(1, cr, "/")
            if slash > 0
                total = Proxy_parseLong(Mid(cr, slash + 1))
            else if code = 200
                total = Proxy_parseLong(Utils_toStr(hdrs["content-length"]))
            end if
            if code = 206 and total > 0
                ba = CreateObject("roByteArray")
                ba.ReadFile(path)
                if ba.Count() > 0 then Proxy_cachePut(0, ba)
            end if
            m.fs.Delete(path)
            return total
        else if type(msg) = "roSGNodeEvent"
            x.AsyncCancel()
            m.fs.Delete(path)
            return 0&
        end if
    end while
    x.AsyncCancel()
    m.fs.Delete(path)
    return 0&
end function

' ---------- Cache de blocos ----------

sub Proxy_cachePut(b as Integer, ba as Object)
    key = b.ToStr()
    if not m.cache.DoesExist(key) then m.cacheOrder.Push(b)
    m.cache[key] = ba
    while m.cacheOrder.Count() > Proxy_cacheMax()
        old = m.cacheOrder.Shift()
        m.cache.Delete(old.ToStr())
    end while
end sub

function Proxy_cacheGet(b as Integer) as Dynamic
    ba = m.cache[b.ToStr()]
    if ba = invalid then return invalid
    ' Marca como usado recentemente
    for i = 0 to m.cacheOrder.Count() - 1
        if m.cacheOrder[i] = b
            m.cacheOrder.Delete(i)
            exit for
        end if
    end for
    m.cacheOrder.Push(b)
    return ba
end function

' Começa a buscar o bloco b (se ainda não está em cache nem a caminho).
' urgent = o player está esperando por ele (ignora o limite de pedidos).
sub Proxy_requestBlock(b as Integer, urgent as Boolean)
    if b < 0 or b > m.lastBlock then return
    key = b.ToStr()
    if m.cache.DoesExist(key) or m.fetches.DoesExist(key) then return
    if not urgent and m.fetches.Count() >= Proxy_maxFetches() then return
    first = Proxy_blockStart(b)
    last = first + Proxy_blockSize() - 1
    if last > m.total - 1 then last = m.total - 1
    x = Proxy_newTransfer()
    x.AddHeader("Range", "bytes=" + first.ToStr() + "-" + last.ToStr())
    path = Proxy_tmpFile()
    if not x.AsyncGetToFile(path)
        m.st.err = "falha ao pedir ao servidor"
        return
    end if
    m.fetches[key] = { b: b, xfer: x, id: x.GetIdentity(), path: path, clock: CreateObject("roTimespan") }
end sub

sub Proxy_onUrl(msg as Object)
    if msg.GetInt() <> 1 then return
    id = msg.GetSourceIdentity()
    f = invalid
    for each key in m.fetches
        if m.fetches[key].id = id
            f = m.fetches[key]
            exit for
        end if
    end for
    if f = invalid then return
    m.fetches.Delete(f.b.ToStr())

    code = msg.GetResponseCode()
    ba = CreateObject("roByteArray")
    if code = 206 or (code = 200 and f.b = 0) then ba.ReadFile(f.path)
    m.fs.Delete(f.path)
    if ba.Count() = 0
        Proxy_blockFailed(f.b, "servidor respondeu " + code.ToStr() + " " + msg.GetFailureReason())
        return
    end if
    m.st.up = m.st.up + 1
    m.fetchFails.Delete(f.b.ToStr())
    Proxy_cachePut(f.b, ba)
end sub

' Até 3 tentativas por bloco; depois desiste das conexões que dependem dele.
sub Proxy_blockFailed(b as Integer, reason as String)
    key = b.ToStr()
    n = Utils_toInt(m.fetchFails[key]) + 1
    m.fetchFails[key] = n
    Utils_log("proxy: bloco " + key + " falhou (" + reason + "), tentativa " + n.ToStr())
    if n < 3 then return
    m.st.err = reason
    for each k in m.conns.Keys()
        c = m.conns[k]
        if c <> invalid and c.phase = "body" and not c.headOnly and c.next <= c.endPos
            if Proxy_blockOf(c.next) = b then Proxy_close(c, reason)
        end if
    end for
end sub

sub Proxy_checkTimeouts()
    for each key in m.fetches.Keys()
        f = m.fetches[key]
        if f.clock.TotalMilliseconds() > 20000
            f.xfer.AsyncCancel()
            m.fs.Delete(f.path)
            m.fetches.Delete(key)
            Proxy_blockFailed(f.b, "servidor demorou demais")
        end if
    end for
end sub

' ---------- Conexões do player ----------

sub Proxy_onSocket(sid as Integer)
    if sid = m.listen.GetID()
        if m.listen.IsReadable()
            s = m.listen.Accept()
            if s <> invalid
                s.SetMessagePort(m.port)
                s.NotifyReadable(true)
                s.SetSendBuf(1048576)
                m.st.acc = m.st.acc + 1
                key = s.GetID().ToStr()
                m.conns[key] = {
                    key: key
                    sock: s
                    phase: "header"
                    req: ""
                    queue: []
                    queued: 0
                    sentBytes: 0&
                    next: 0&
                    endPos: -1&
                    headOnly: false
                }
            end if
        end if
        return
    end if

    c = m.conns[sid.ToStr()]
    if c = invalid then return
    if not c.sock.IsReadable() then return
    buf = CreateObject("roByteArray")
    buf[4095] = 0
    n = c.sock.Receive(buf, 0, 4096)
    if n = 0
        Proxy_close(c, "player fechou")
        return
    else if n < 0
        if not (c.sock.eAgain() or c.sock.eWouldBlock()) then Proxy_close(c, "player fechou")
        return
    end if
    if c.phase <> "header" then return   ' ignora o que vier depois do pedido
    part = CreateObject("roByteArray")
    for i = 0 to n - 1
        part.Push(buf[i])
    end for
    c.req = c.req + part.ToAsciiString()
    if Instr(1, c.req, chr(13) + chr(10) + chr(13) + chr(10)) > 0 or Instr(1, c.req, chr(10) + chr(10)) > 0
        Proxy_startResponse(c)
    else if Len(c.req) > 16384
        Proxy_close(c, "pedido inválido")
    end if
end sub

sub Proxy_startResponse(c as Object)
    lines = c.req.Split(chr(10))
    parts = lines[0].Trim().Split(" ")
    method = UCase(parts[0])
    rangeHdr = ""
    for each ln in lines
        l = ln.Trim()
        if LCase(Left(l, 6)) = "range:" then rangeHdr = LCase(Mid(l, 7).Trim())
    end for

    total = m.total
    first = 0&
    last = total - 1
    partial = false
    if Left(rangeHdr, 6) = "bytes="
        spec = Mid(rangeHdr, 7)
        comma = Instr(1, spec, ",")
        if comma > 0 then spec = Left(spec, comma - 1)
        dash = Instr(1, spec, "-")
        if dash > 0
            a = Left(spec, dash - 1).Trim()
            b = Mid(spec, dash + 1).Trim()
            partial = true
            if a = ""
                ' bytes=-N : os últimos N bytes
                first = total - Proxy_parseLong(b)
                if first < 0 then first = 0&
            else
                first = Proxy_parseLong(a)
                if b <> "" then last = Proxy_parseLong(b)
            end if
            if last > total - 1 then last = total - 1
        end if
    end if

    crlf = chr(13) + chr(10)
    c.phase = "body"
    if first > last or first >= total
        head = "HTTP/1.1 416 Range Not Satisfiable" + crlf + "Content-Range: bytes */" + total.ToStr() + crlf + "Content-Length: 0" + crlf + "Connection: close" + crlf + crlf
        Proxy_enqueueText(c, head)
        c.headOnly = true
        return
    end if

    length = last - first + 1
    if partial
        head = "HTTP/1.1 206 Partial Content" + crlf
        head = head + "Content-Range: bytes " + first.ToStr() + "-" + last.ToStr() + "/" + total.ToStr() + crlf
    else
        head = "HTTP/1.1 200 OK" + crlf
    end if
    head = head + "Content-Type: video/mp4" + crlf
    head = head + "Accept-Ranges: bytes" + crlf
    head = head + "Content-Length: " + length.ToStr() + crlf
    head = head + "Connection: close" + crlf + crlf
    m.st.req = m.st.req + 1
    m.st.last = method + " " + rangeHdr
    Utils_log("proxy: " + method + " " + rangeHdr + " -> " + first.ToStr() + "-" + last.ToStr())

    c.next = first
    c.endPos = last
    c.headOnly = (method = "HEAD")
    Proxy_enqueueText(c, head)
end sub

sub Proxy_enqueueText(c as Object, text as String)
    ba = CreateObject("roByteArray")
    ba.FromAsciiString(text)
    c.queue.Push({ ba: ba, off: 0, stop: ba.Count() })
    c.queued = c.queued + ba.Count()
end sub

' Põe na fila de envio os blocos que já estão em cache e pede os que faltam.
sub Proxy_feed(c as Object)
    if c.headOnly then return
    bs = Proxy_blockSize()
    while c.next <= c.endPos and c.queued < bs * 2
        b = Proxy_blockOf(c.next)
        ba = Proxy_cacheGet(b)
        if ba = invalid
            Proxy_requestBlock(b, true)
            exit while
        end if
        m.st.hit = m.st.hit + 1
        start = Proxy_blockStart(b)
        off = Proxy_int(c.next - start)
        stopAt = ba.Count()
        remain = c.endPos - c.next + 1
        if remain < stopAt - off then stopAt = off + Proxy_int(remain)
        if stopAt <= off
            ' bloco menor que o esperado: não há como continuar
            Proxy_close(c, "bloco incompleto do servidor")
            return
        end if
        c.queue.Push({ ba: ba, off: off, stop: stopAt })
        c.queued = c.queued + (stopAt - off)
        c.next = c.next + (stopAt - off)
    end while

    ' Leitura antecipada só depois que o player consumiu algo (não em sondagens)
    if c.next <= c.endPos and c.sentBytes > bs * 2
        b = Proxy_blockOf(c.next)
        lastB = Proxy_blockOf(c.endPos)
        for k = 1 to Proxy_readAhead()
            if b + k > lastB then exit for
            Proxy_requestBlock(b + k, false)
        end for
    end if
end sub

' Envia o que der sem bloquear.
function Proxy_pump(c as Object) as Integer
    sent = 0
    while c.queue.Count() > 0
        item = c.queue[0]
        remaining = item.stop - item.off
        if remaining <= 0
            c.queue.Shift()
        else
            n = c.sock.Send(item.ba, item.off, remaining)
            if n > 0
                item.off = item.off + n
                c.queued = c.queued - n
                c.sentBytes = c.sentBytes + n
                sent = sent + n
            else if n = 0 or c.sock.eAgain() or c.sock.eWouldBlock()
                exit while   ' buffer do socket cheio: tenta na próxima volta
            else
                ' o player abandonou a conexão (normal ao avançar ou ao sair)
                Proxy_close(c, "player fechou")
                return sent
            end if
        end if
    end while

    finished = c.headOnly or c.next > c.endPos
    if finished and c.queue.Count() = 0 then Proxy_close(c, "concluído")
    return sent
end function

sub Proxy_close(c as Object, reason as String)
    if c = invalid then return
    c.queue = []
    c.sock.Close()
    m.conns.Delete(c.key)
    if reason <> "concluído" and reason <> "player fechou" and reason <> "fim" then m.st.err = reason
    Utils_log("proxy: conexão encerrada (" + reason + ")")
end sub
