sub init()
    m.grid = m.top.findNode("grid")
    m.emptyLabel = m.top.findNode("emptyLabel")
    m.loading = m.top.findNode("loading")
    m.errorView = m.top.findNode("errorView")
    m.started = false
    m.grid.observeField("itemSelected", "onItemSelected")
    m.errorView.observeField("action", "onErrorAction")
    m.top.observeField("lifecycle", "onLifecycle")
end sub

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        if not m.started
            m.started = true
            load()
        else
            restoreFocus()
        end if
    else if state = "close"
        Api_cancelAll()
        m.grid.content = invalid
    end if
end sub

sub load()
    m.errorView.visible = false
    m.emptyLabel.visible = false
    m.loading.text = "Carregando categorias..."
    m.loading.visible = true
    m.top.setFocus(true)
    Api_run("catalog.categories", {}, "onCategories")
end sub

sub onCategories(event as Object)
    r = Api_take(event)
    m.loading.visible = false
    if not r.response.ok
        m.errorView.title = "Não foi possível carregar as categorias"
        m.errorView.message = Api_errorMessage(r.response)
        m.errorView.visible = true
        m.errorView.setFocus(true)
        return
    end if
    cats = r.response.data.categories
    root = CreateObject("roSGNode", "ContentNode")
    if Utils_isArray(cats)
        for each c in cats
            root.appendChild(Content_category(c))
        end for
    end if
    m.grid.content = root
    if root.getChildCount() = 0
        m.emptyLabel.visible = true
    else
        m.grid.setFocus(true)
    end if
end sub

sub onItemSelected(event as Object)
    node = m.grid.content.getChild(event.getData())
    if node = invalid then return
    cat = node.payload
    Nav_push("CatalogScreen", { mode: "category", categoryId: cat.id, title: Utils_toStr(cat.name) })
end sub

sub onErrorAction(event as Object)
    action = event.getData()
    if action = "retry"
        load()
    else if action = "settings"
        Nav_push("SettingsScreen", {})
    end if
end sub

sub restoreFocus()
    if m.errorView.visible
        m.errorView.setFocus(true)
    else if m.grid.content <> invalid and m.grid.content.getChildCount() > 0
        m.grid.setFocus(true)
    else
        m.top.setFocus(true)
    end if
end sub
