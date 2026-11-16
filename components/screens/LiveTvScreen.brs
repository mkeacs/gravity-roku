' ============================================================
' LiveTvScreen.brs - grupos (ordenados por priority) e canais ativos.
' Guia (now-and-next) atualizado a cada 60 s; se vier vazio, a área
' de programação simplesmente fica em branco.
' ============================================================

sub init()
    m.groupsList = m.top.findNode("groups")
    m.channelsGrid = m.top.findNode("channels")
    m.emptyLabel = m.top.findNode("emptyLabel")
    m.loading = m.top.findNode("loading")
    m.errorView = m.top.findNode("errorView")
    m.guideTimer = m.top.findNode("guideTimer")

    m.started = false
    m.groups = []
    m.channels = []
    m.shown = []
    m.guide = {}
    m.groupIndex = 0
    m.area = "channels"

    m.groupsList.observeField("itemFocused", "onGroupFocused")
    m.groupsList.observeField("itemSelected", "onGroupSelected")
    m.channelsGrid.observeField("itemSelected", "onChannelSelected")
    m.guideTimer.observeField("fire", "onGuideTimer")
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
        m.guideTimer.control = "start"
    else if state = "hide"
        m.guideTimer.control = "stop"
    else if state = "close"
        m.guideTimer.control = "stop"
        Api_cancelAll()
        m.channelsGrid.content = invalid
    end if
end sub

sub load()
    m.errorView.visible = false
    m.emptyLabel.visible = false
    m.loading.text = "Carregando canais..."
    m.loading.visible = true
    m.top.setFocus(true)
    Api_run("live.channels", {}, "onChannels")
    Api_run("live.guide", {}, "onGuide")
end sub

sub onChannels(event as Object)
    r = Api_take(event)
    m.loading.visible = false
    if not r.response.ok
        m.errorView.title = "Não foi possível carregar os canais"
        m.errorView.message = Api_errorMessage(r.response)
        m.errorView.visible = true
        m.errorView.setFocus(true)
        return
    end if
    m.groups = r.response.data.groups
    m.channels = r.response.data.channels
    if not Utils_isArray(m.groups) then m.groups = []
    if not Utils_isArray(m.channels) then m.channels = []

    root = CreateObject("roSGNode", "ContentNode")
    c = root.createChild("ContentNode")
    c.title = "Todos (" + m.channels.Count().ToStr() + ")"
    for each g in m.groups
        c = root.createChild("ContentNode")
        c.title = g.name + " (" + Utils_toStr(g.count) + ")"
    end for
    m.groupsList.content = root

    if m.channels.Count() = 0
        m.emptyLabel.visible = true
        m.area = "groups"
        m.groupsList.setFocus(true)
        return
    end if
    selectGroup(0)
    setArea("channels")
end sub

sub onGuide(event as Object)
    r = Api_take(event)
    if not r.response.ok or not Utils_isAA(r.response.data) then return
    guide = r.response.data.guide
    if not Utils_isAA(guide) then return
    m.guide = guide
    applyGuide()
end sub

sub onGuideTimer()
    Api_run("live.guide", {}, "onGuide")
end sub

' Atualiza as linhas de programação dos canais exibidos
sub applyGuide()
    content = m.channelsGrid.content
    if content = invalid then return
    for i = 0 to content.getChildCount() - 1
        n = content.getChild(i)
        Content_applyGuide(n, m.guide[n.id])
    end for
end sub

sub selectGroup(idx as Integer)
    m.groupIndex = idx
    groupName = ""
    if idx > 0 and idx - 1 < m.groups.Count() then groupName = m.groups[idx - 1].name
    m.shown = []
    root = CreateObject("roSGNode", "ContentNode")
    for each ch in m.channels
        if groupName = "" or ch.group = groupName
            m.shown.Push(ch)
            n = Content_channel(ch)
            Content_applyGuide(n, m.guide[ch.id])
            root.appendChild(n)
        end if
    end for
    m.channelsGrid.content = root
end sub

sub onGroupFocused(event as Object)
    idx = event.getData()
    if idx <> m.groupIndex then selectGroup(idx)
end sub

sub onGroupSelected()
    if m.shown.Count() > 0 then setArea("channels")
end sub

sub onChannelSelected(event as Object)
    idx = event.getData()
    if idx < 0 or idx >= m.shown.Count() then return
    Nav_push("LivePlayerScreen", { channels: m.shown, index: idx })
end sub

sub setArea(area as String)
    m.area = area
    if area = "channels" and m.shown.Count() > 0
        m.channelsGrid.setFocus(true)
    else
        m.area = "groups"
        m.groupsList.setFocus(true)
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

sub onErrorAction(event as Object)
    action = event.getData()
    if action = "retry"
        load()
    else if action = "settings"
        Nav_push("SettingsScreen", {})
    end if
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.loading.visible or m.errorView.visible then return false
    if key = "left" and m.area = "channels"
        setArea("groups")
        return true
    else if key = "right" and m.area = "groups"
        setArea("channels")
        return true
    end if
    return false
end function
