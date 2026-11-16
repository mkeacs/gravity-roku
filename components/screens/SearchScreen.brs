' ============================================================
' SearchScreen.brs
' MiniKeyboard (compacto) à esquerda; resultados à direita.
' Respostas antigas são descartadas (só vale a última busca digitada).
' ============================================================

sub init()
    m.kbHolder = m.top.findNode("kbHolder")
    m.results = m.top.findNode("results")
    m.status = m.top.findNode("status")
    m.debounce = m.top.findNode("debounce")

    m.kb = CreateObject("roSGNode", "MiniKeyboard")
    if m.kb = invalid then m.kb = CreateObject("roSGNode", "Keyboard")
    m.kbHolder.appendChild(m.kb)
    tb = m.kb.textEditBox
    if tb <> invalid
        tb.hintText = "Buscar"
        tb.maxTextLength = 60
    end if

    m.started = false
    m.area = "keyboard"
    m.lastQuery = ""
    m.pendingQuery = ""
    m.content = invalid

    m.kb.observeField("text", "onText")
    m.debounce.observeField("fire", "onDebounce")
    m.results.observeField("rowItemSelected", "onResultSelected")
    m.top.observeField("lifecycle", "onLifecycle")
end sub

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        m.started = true
        restoreFocus()
    else if state = "close"
        m.debounce.control = "stop"
        Api_cancelAll()
        m.results.content = invalid
    end if
end sub

sub onText()
    m.debounce.control = "stop"
    m.debounce.control = "start"
end sub

sub onDebounce()
    q = m.kb.text.Trim()
    if q = m.lastQuery then return
    m.lastQuery = q
    if Len(q) < 2
        clearResults("Digite pelo menos 2 letras.")
        return
    end if
    m.status.text = "Buscando """ + q + """..."
    m.status.visible = true
    Api_run("search.all", { query: q }, "onSearch", { query: q })
end sub

sub clearResults(msg as String)
    m.content = invalid
    m.results.content = invalid
    m.results.visible = false
    m.status.text = msg
    m.status.visible = true
    if m.area = "results" then setArea("keyboard")
end sub

sub onSearch(event as Object)
    r = Api_take(event)
    q = Utils_toStr(r.context.query)
    if q <> m.lastQuery then return   ' resposta de uma busca antiga
    if not r.response.ok
        clearResults(Api_errorMessage(r.response))
        return
    end if
    d = r.response.data
    root = CreateObject("roSGNode", "ContentNode")
    addRow(root, "Filmes", d.movies)
    addRow(root, "Séries", d.series)
    addRow(root, "Novelas", d.novelas)
    if root.getChildCount() = 0
        clearResults("Nada encontrado para """ + q + """.")
        return
    end if
    m.content = root
    m.results.content = root
    m.results.visible = true
    m.status.visible = false
end sub

sub addRow(root as Object, title as String, items as Dynamic)
    if not Utils_isArray(items) or items.Count() = 0 then return
    row = root.createChild("ContentNode")
    row.title = title + " (" + items.Count().ToStr() + ")"
    row.appendChildren(Content_itemsToNodes(items))
end sub

sub onResultSelected(event as Object)
    sel = event.getData()
    if m.content = invalid or not Utils_isArray(sel) then return
    row = m.content.getChild(sel[0])
    if row = invalid then return
    node = row.getChild(sel[1])
    if node = invalid then return
    item = node.payload
    if item.kind = "series" or item.kind = "novela"
        Nav_push("SeriesDetailsScreen", { item: item })
    else
        Nav_push("MovieDetailsScreen", { item: item })
    end if
end sub

sub setArea(area as String)
    if area = "results" and m.content <> invalid
        m.area = "results"
        m.results.setFocus(true)
    else
        m.area = "keyboard"
        m.kb.setFocus(true)
    end if
end sub

sub restoreFocus()
    setArea(m.area)
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if key = "right" and m.area = "keyboard" and m.content <> invalid
        setArea("results")
        return true
    else if key = "left" and m.area = "results"
        setArea("keyboard")
        return true
    else if key = "back" and m.area = "results"
        setArea("keyboard")
        return true
    end if
    return false
end function
