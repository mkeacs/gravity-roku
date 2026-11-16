' ============================================================
' HomeScreen.brs
' - Banner com destaques (home.featured) e fundo com transição suave
' - Fileiras: Continuar assistindo, fixas e categorias (sob demanda)
' - Menu superior
' ============================================================

sub init()
    m.bgA = m.top.findNode("bgA")
    m.bgB = m.top.findNode("bgB")
    m.hero = m.top.findNode("hero")
    m.rows = m.top.findNode("rows")
    m.menu = m.top.findNode("menu")
    m.emptyLabel = m.top.findNode("emptyLabel")
    m.loading = m.top.findNode("loading")
    m.errorView = m.top.findNode("errorView")
    m.dim = m.top.findNode("dim")
    m.topShade = m.top.findNode("topShade")
    m.toRowsAnim = m.top.findNode("toRowsAnim")
    m.toBannerAnim = m.top.findNode("toBannerAnim")
    m.fadeToA = m.top.findNode("fadeToA")
    m.fadeToB = m.top.findNode("fadeToB")

    m.started = false
    m.area = "banner"
    m.layout = "banner"
    m.hasHero = false
    m.content = invalid
    m.continueItems = []
    m.focusedRow = 0
    m.activeBg = ""
    m.pendingBgUri = ""

    m.menu.items = [
        { id: "home", title: "Início" }
        { id: "movies", title: "Filmes" }
        { id: "series", title: "Séries" }
        { id: "novelas", title: "Novelas" }
        { id: "live", title: "TV Ao Vivo" }
        { id: "categories", title: "Categorias" }
        { id: "search", title: "Busca" }
        { id: "settings", title: "Configurações" }
    ]
    m.menu.activeId = "home"

    m.menu.observeField("selected", "onMenuSelected")
    m.hero.observeField("action", "onHeroAction")
    m.hero.observeField("currentItem", "onHeroItem")
    m.rows.observeField("rowItemSelected", "onRowItemSelected")
    m.rows.observeField("rowItemFocused", "onRowItemFocused")
    m.errorView.observeField("action", "onErrorAction")
    m.bgA.observeField("loadStatus", "onBgStatus")
    m.bgB.observeField("loadStatus", "onBgStatus")
    m.fadeToA.observeField("state", "onFadeState")
    m.fadeToB.observeField("state", "onFadeState")
    m.top.observeField("lifecycle", "onLifecycle")
end sub

' ---------- Ciclo de vida ----------

sub onLifecycle(event as Object)
    state = event.getData()
    if state = "show"
        if not m.started
            m.started = true
            loadAll()
        else
            refreshContinue()
            restoreFocus()
        end if
    else if state = "hide"
        m.hero.paused = true
    else if state = "close"
        Api_cancelAll()
        m.hero.paused = true
        m.rows.content = invalid
        m.content = invalid
        m.bgA.uri = ""
        m.bgB.uri = ""
    end if
end sub

sub restoreFocus()
    if m.errorView.visible
        m.errorView.setFocus(true)
    else if m.loading.visible
        m.top.setFocus(true)
    else
        setArea(m.area)
    end if
end sub

' ---------- Carga inicial ----------

sub loadAll()
    m.errorView.visible = false
    m.emptyLabel.visible = false
    m.loading.text = "Carregando..."
    m.loading.visible = true
    m.top.setFocus(true)
    m.pending = 2
    m.sectionsError = invalid
    m.featuredItems = []
    m.sections = []
    Api_run("home.featured", {}, "onFeatured")
    Api_run("home.sections", {}, "onSections")
end sub

sub onFeatured(event as Object)
    r = Api_take(event)
    if r.response.ok and Utils_isAA(r.response.data) and Utils_isArray(r.response.data.items)
        m.featuredItems = r.response.data.items
    end if
    stepInitial()
end sub

sub onSections(event as Object)
    r = Api_take(event)
    if r.response.ok and Utils_isAA(r.response.data) and Utils_isArray(r.response.data.sections)
        m.sections = r.response.data.sections
    else
        m.sectionsError = r.response
    end if
    stepInitial()
end sub

sub stepInitial()
    m.pending = m.pending - 1
    if m.pending > 0 then return
    m.loading.visible = false

    if m.sectionsError <> invalid and m.featuredItems.Count() = 0
        m.errorView.title = "Não foi possível carregar o catálogo"
        m.errorView.message = Api_errorMessage(m.sectionsError)
        m.errorView.visible = true
        m.errorView.setFocus(true)
        return
    end if
    if m.sectionsError <> invalid then Ui_toast("Algumas fileiras não puderam ser carregadas.")

    m.hasHero = m.featuredItems.Count() > 0
    m.hero.visible = m.hasHero
    if m.hasHero then m.hero.items = m.featuredItems

    buildRows(m.sections)
    m.sections = []
    refreshContinue()

    if m.hasHero
        applyLayout("banner")
        setArea("banner")
    else if hasRows()
        applyLayout("rows")
        setArea("rows")
    else
        applyLayout("rows")
        m.emptyLabel.visible = true
        setArea("menu")
    end if
end sub

sub onErrorAction(event as Object)
    action = event.getData()
    if action = "retry"
        loadAll()
    else if action = "settings"
        Nav_push("SettingsScreen", {})
    end if
end sub

' ---------- Áreas de foco / layout ----------

sub applyLayout(layout as String)
    m.toRowsAnim.control = "stop"
    m.toBannerAnim.control = "stop"
    m.layout = layout
    if layout = "rows"
        m.rows.translation = [80, 150]
        m.hero.opacity = 0
        m.dim.opacity = 0.82
        m.topShade.opacity = 1
    else
        m.rows.translation = [80, 950]
        m.hero.opacity = 1
        m.dim.opacity = 0
        m.topShade.opacity = 0
    end if
end sub

sub animateTo(layout as String)
    if m.layout = layout then return
    m.layout = layout
    if layout = "rows"
        m.toBannerAnim.control = "stop"
        m.toRowsAnim.control = "start"
    else
        m.toRowsAnim.control = "stop"
        m.toBannerAnim.control = "start"
    end if
end sub

sub setArea(area as String)
    m.area = area
    if area = "rows"
        if m.hasHero then animateTo("rows")
        m.rows.setFocus(true)
    else if area = "banner"
        animateTo("banner")
        m.hero.setFocus(true)
    else
        if m.hasHero then animateTo("banner")
        m.menu.setFocus(true)
    end if
    m.hero.paused = not (m.hasHero and area <> "rows")
end sub

function hasRows() as Boolean
    return m.content <> invalid and m.content.getChildCount() > 0
end function

' ---------- Fileiras ----------

sub buildRows(sections as Object)
    root = CreateObject("roSGNode", "ContentNode")
    if m.continueItems.Count() > 0 then root.appendChild(makeContinueRow(m.continueItems))
    for each s in sections
        if Utils_isAA(s) then root.appendChild(Content_row(s))
    end for
    m.content = root
    updateRowLayout()
    m.rows.content = root
    ensureRowsLoaded(0)
end sub

function makeContinueRow(items as Object) as Object
    return Content_row({ id: "continue", title: "Continuar assistindo", rowType: "poster", items: items })
end function

' Alturas e tamanhos por fileira (pôster 2:3 ou cartão de canal 16:9)
sub updateRowLayout()
    if m.content = invalid then return
    count = m.content.getChildCount()
    if count = 0 then return
    heights = []
    sizes = []
    spacings = []
    for i = 0 to count - 1
        row = m.content.getChild(i)
        if row.rowType = "channel"
            heights.Push(300)
            sizes.Push([300, 169])
        else
            heights.Push(450)
            sizes.Push([220, 330])
        end if
        spacings.Push([24, 0])
    end for
    m.rows.rowHeights = heights
    m.rows.rowItemSize = sizes
    m.rows.rowItemSpacing = spacings
end sub

function findRow(sectionId as String) as Integer
    if m.content = invalid then return -1
    for i = 0 to m.content.getChildCount() - 1
        if m.content.getChild(i).sectionId = sectionId then return i
    end for
    return -1
end function

' Carrega as fileiras "idle" do foco atual até 3 abaixo dele
sub ensureRowsLoaded(fromRow as Integer)
    if m.content = invalid then return
    count = m.content.getChildCount()
    if fromRow < 0 then fromRow = 0
    last = fromRow + 3
    if last > count - 1 then last = count - 1
    if fromRow > last then return
    for i = fromRow to last
        row = m.content.getChild(i)
        if row <> invalid and row.loadState = "idle" and row.lazyOp <> ""
            row.loadState = "loading"
            Api_run(row.lazyOp, row.lazyParams, "onRowLoaded", { sectionId: row.sectionId })
        end if
    end for
end sub

sub onRowItemFocused(event as Object)
    sel = event.getData()
    if Utils_isArray(sel) and sel.Count() > 0
        m.focusedRow = sel[0]
        ensureRowsLoaded(m.focusedRow)
    end if
end sub

sub onRowLoaded(event as Object)
    r = Api_take(event)
    if m.content = invalid then return
    idx = findRow(Utils_toStr(r.context.sectionId))
    if idx < 0 then return
    row = m.content.getChild(idx)
    items = []
    if r.response.ok and Utils_isAA(r.response.data) and Utils_isArray(r.response.data.items) then items = r.response.data.items
    if items.Count() = 0
        ' Fileira vazia (ou com erro) é escondida
        removeRowAt(idx)
        return
    end if
    row.removeChildrenIndex(row.getChildCount(), 0)
    row.appendChildren(Content_itemsToNodes(items))
    row.loadState = "loaded"
end sub

sub removeRowAt(idx as Integer)
    m.content.removeChildIndex(idx)
    if m.focusedRow > idx then m.focusedRow = m.focusedRow - 1
    if m.content.getChildCount() = 0
        if not m.hasHero then m.emptyLabel.visible = true
        if m.area = "rows"
            if m.hasHero
                setArea("banner")
            else
                setArea("menu")
            end if
        end if
        return
    end if
    updateRowLayout()
    ensureRowsLoaded(m.focusedRow)
end sub

' ---------- Continuar assistindo ----------

sub refreshContinue()
    user = Storage_getUser()
    if user = invalid then return
    Api_run("progress.continueWatching", { entries: History_list(user.id) }, "onContinue")
end sub

sub onContinue(event as Object)
    r = Api_take(event)
    if not r.response.ok or not Utils_isAA(r.response.data) then return
    items = r.response.data.items
    if not Utils_isArray(items) then items = []
    m.continueItems = items
    if m.content = invalid then return

    idx = findRow("continue")
    if items.Count() = 0
        if idx >= 0 then removeRowAt(idx)
        return
    end if
    if idx >= 0
        row = m.content.getChild(idx)
        row.removeChildrenIndex(row.getChildCount(), 0)
        row.appendChildren(Content_itemsToNodes(items))
    else
        m.content.insertChild(makeContinueRow(items), 0)
        updateRowLayout()
        m.emptyLabel.visible = false
        if m.area = "rows"
            m.focusedRow = 0
            m.rows.jumpToRowItem = [0, 0]
        end if
    end if
end sub

' ---------- Seleção ----------

sub onRowItemSelected(event as Object)
    sel = event.getData()
    if m.content = invalid or not Utils_isArray(sel) then return
    row = m.content.getChild(sel[0])
    if row = invalid then return
    node = row.getChild(sel[1])
    if node = invalid or node.itemKind = "loading" then return
    if node.itemKind = "channel"
        ' O player recebe os canais da fileira (cima/baixo navega entre eles)
        channels = []
        for i = 0 to row.getChildCount() - 1
            c = row.getChild(i)
            if c.itemKind = "channel" then channels.Push(c.payload)
        end for
        Nav_push("LivePlayerScreen", { channels: channels, index: sel[1] })
        return
    end if
    ' No "Continuar assistindo" o item toca direto de onde parou
    openItem(node.payload, row.sectionId = "continue")
end sub

sub openItem(item as Object, play as Boolean)
    if not Utils_isAA(item) then return
    kind = Utils_toStr(item.kind)
    if kind = "series" or kind = "novela"
        Nav_push("SeriesDetailsScreen", { item: item })
    else if kind = "episode"
        ' No "Continuar assistindo" o título do episódio é o nome da série
        Nav_push("PlayerScreen", { id: Utils_toStr(item.id), seriesTitle: Utils_toStr(item.title) })
    else if play
        Nav_push("PlayerScreen", { id: Utils_toStr(item.id) })
    else
        Nav_push("MovieDetailsScreen", { item: item })
    end if
end sub

sub onHeroAction(event as Object)
    a = event.getData()
    if not Utils_isAA(a) then return
    openItem(a.item, a.name = "play")
end sub

sub onMenuSelected(event as Object)
    id = event.getData()
    if id = "home"
        if m.hasHero
            setArea("banner")
        else if hasRows()
            setArea("rows")
        end if
    else if id = "movies"
        Nav_push("CatalogScreen", { mode: "movies", title: "Filmes" })
    else if id = "series"
        Nav_push("CatalogScreen", { mode: "series", title: "Séries" })
    else if id = "novelas"
        Nav_push("CatalogScreen", { mode: "novela", title: "Novelas" })
    else if id = "live"
        Nav_push("LiveTvScreen", {})
    else if id = "categories"
        Nav_push("CategoriesScreen", {})
    else if id = "search"
        Nav_push("SearchScreen", {})
    else if id = "settings"
        Nav_push("SettingsScreen", {})
    end if
end sub

' ---------- Fundo (backdrop) com transição ----------

sub onHeroItem(event as Object)
    item = event.getData()
    if not Utils_isAA(item) then return
    uri = Utils_toStr(item.backdropUrl)
    if uri = "" then uri = Utils_toStr(item.posterUrl)
    showBackdrop(uri)
end sub

sub showBackdrop(uri as String)
    m.pendingBgUri = uri
    if uri = "" then return
    if m.activeBg = "A"
        target = m.bgB
    else
        target = m.bgA
    end if
    if target.uri = uri and target.loadStatus = "ready"
        crossfadeTo(target)
    else
        target.uri = uri
    end if
end sub

sub onBgStatus(event as Object)
    node = event.getRoSGNode()
    if event.getData() = "ready" and node.uri = m.pendingBgUri then crossfadeTo(node)
end sub

sub crossfadeTo(node as Object)
    if node.isSameNode(m.bgA)
        if m.activeBg = "A" then return
        m.activeBg = "A"
        m.fadeToB.control = "stop"
        m.fadeToA.control = "start"
    else
        if m.activeBg = "B" then return
        m.activeBg = "B"
        m.fadeToA.control = "stop"
        m.fadeToB.control = "start"
    end if
end sub

' Ao fim da transição, libera a imagem que saiu (memória)
sub onFadeState(event as Object)
    if event.getData() <> "stopped" then return
    if m.activeBg = "A" and m.bgB.uri <> m.pendingBgUri
        m.bgB.uri = ""
    else if m.activeBg = "B" and m.bgA.uri <> m.pendingBgUri
        m.bgA.uri = ""
    end if
end sub

' ---------- Teclas ----------

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.loading.visible or m.errorView.visible then return false

    if key = "options"
        Nav_push("SearchScreen", {})
        return true
    end if

    if m.area = "banner"
        if key = "up" or key = "back"
            setArea("menu")
            return true
        else if key = "down"
            if hasRows() then setArea("rows")
            return true
        end if
    else if m.area = "menu"
        if key = "down"
            if m.hasHero
                setArea("banner")
            else if hasRows()
                setArea("rows")
            end if
            return true
        end if
    else if m.area = "rows"
        if key = "back"
            m.focusedRow = 0
            m.rows.jumpToRowItem = [0, 0]
        end if
        if key = "up" or key = "back"
            if m.hasHero
                setArea("banner")
            else
                setArea("menu")
            end if
            return true
        end if
    end if
    return false
end function
