' ============================================================
' CatalogScreen.brs - grade paginada de filmes, séries, novelas ou categoria.
' ============================================================

sub init()
    m.titleLabel = m.top.findNode("titleLabel")
    m.countLabel = m.top.findNode("countLabel")
    m.grid = m.top.findNode("grid")
    m.emptyLabel = m.top.findNode("emptyLabel")
    m.moreLabel = m.top.findNode("moreLabel")
    m.loading = m.top.findNode("loading")
    m.errorView = m.top.findNode("errorView")

    m.pageSize = 30
    m.started = false
    m.grid.observeField("itemFocused", "onItemFocused")
    m.grid.observeField("itemSelected", "onItemSelected")
    m.errorView.observeField("action", "onErrorAction")
    m.top.observeField("lifecycle", "onLifecycle")
end sub

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        if not m.started
            m.started = true
            setup()
        else
            restoreFocus()
        end if
    else if state = "close"
        Api_cancelAll()
        m.grid.content = invalid
    end if
end sub

sub setup()
    p = m.top.params
    if not Utils_isAA(p) then p = {}
    m.mode = Utils_toStr(p.mode)
    if m.mode = "" then m.mode = "movies"
    m.categoryId = p.categoryId
    title = Utils_toStr(p.title)
    if title = ""
        if m.mode = "series"
            title = "Séries"
        else if m.mode = "novela"
            title = "Novelas"
        else
            title = "Filmes"
        end if
    end if
    m.titleLabel.text = title
    reload()
end sub

sub reload()
    m.content = CreateObject("roSGNode", "ContentNode")
    m.grid.content = m.content
    m.offset = 0
    m.hasMore = true
    m.loadingPage = false
    m.errorView.visible = false
    m.emptyLabel.visible = false
    m.loading.text = "Carregando..."
    m.loading.visible = true
    m.top.setFocus(true)
    loadPage()
end sub

sub loadPage()
    if m.loadingPage or not m.hasMore then return
    m.loadingPage = true
    if m.offset > 0 then m.moreLabel.visible = true
    if m.mode = "series" or m.mode = "novela"
        Api_run("catalog.series", { kind: m.mode, offset: m.offset, limit: m.pageSize }, "onPage")
    else
        params = { offset: m.offset, limit: m.pageSize }
        if m.mode = "category" then params.categoryId = m.categoryId
        Api_run("catalog.movies", params, "onPage")
    end if
end sub

sub onPage(event as Object)
    r = Api_take(event)
    m.loadingPage = false
    m.moreLabel.visible = false
    first = (m.offset = 0)
    m.loading.visible = false

    if not r.response.ok
        if first
            m.errorView.title = "Não foi possível carregar"
            m.errorView.message = Api_errorMessage(r.response)
            m.errorView.visible = true
            m.errorView.setFocus(true)
        else
            Ui_toast(Api_errorMessage(r.response))
        end if
        return
    end if

    data = r.response.data
    items = []
    if Utils_isAA(data) and Utils_isArray(data.items) then items = data.items
    if items.Count() > 0 then m.content.appendChildren(Content_itemsToNodes(items))
    m.hasMore = Utils_isAA(data) and Utils_isTrue(data.hasMore)
    if Utils_isAA(data) and Utils_isNumber(data.nextOffset)
        m.offset = data.nextOffset
    else
        m.offset = m.offset + items.Count()
    end if

    total = m.content.getChildCount()
    if total = 1
        m.countLabel.text = "1 título"
    else
        m.countLabel.text = total.ToStr() + " títulos"
    end if
    if m.hasMore then m.countLabel.text = m.countLabel.text + "+"

    if first
        if total = 0
            m.emptyLabel.visible = true
            m.top.setFocus(true)
        else
            m.grid.setFocus(true)
        end if
    end if
end sub

' Carrega a próxima página quando o foco chega às 2 últimas linhas
sub onItemFocused(event as Object)
    idx = event.getData()
    if idx >= m.content.getChildCount() - 14 then loadPage()
end sub

sub onItemSelected(event as Object)
    node = m.content.getChild(event.getData())
    if node = invalid or node.itemKind <> "media" then return
    item = node.payload
    if item.kind = "series" or item.kind = "novela"
        Nav_push("SeriesDetailsScreen", { item: item })
    else
        Nav_push("MovieDetailsScreen", { item: item })
    end if
end sub

sub onErrorAction(event as Object)
    action = event.getData()
    if action = "retry"
        reload()
    else if action = "settings"
        Nav_push("SettingsScreen", {})
    end if
end sub

sub restoreFocus()
    if m.errorView.visible
        m.errorView.setFocus(true)
    else if m.content <> invalid and m.content.getChildCount() > 0
        m.grid.setFocus(true)
    else
        m.top.setFocus(true)
    end if
end sub
