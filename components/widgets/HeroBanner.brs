sub init()
    m.kindLabel = m.top.findNode("kindLabel")
    m.titleLabel = m.top.findNode("titleLabel")
    m.star = m.top.findNode("star")
    m.ratingLabel = m.top.findNode("ratingLabel")
    m.metaLabel = m.top.findNode("metaLabel")
    m.overviewLabel = m.top.findNode("overviewLabel")
    m.playBtn = m.top.findNode("playBtn")
    m.infoBtn = m.top.findNode("infoBtn")
    m.dots = m.top.findNode("dots")
    m.timer = m.top.findNode("rotateTimer")

    m.focusIndex = 0
    m.playBtn.observeField("selected", "onPlay")
    m.infoBtn.observeField("selected", "onInfo")
    m.playBtn.observeField("actualWidth", "layoutButtons")
    m.timer.observeField("fire", "onTimer")
    m.top.observeField("focusedChild", "onFocusChanged")
    layoutButtons()
end sub

sub layoutButtons()
    m.infoBtn.translation = [m.playBtn.actualWidth + 24, 0]
end sub

sub onItems()
    items = m.top.items
    m.dots.removeChildrenIndex(m.dots.getChildCount(), 0)
    if items = invalid or items.Count() = 0 then return
    for i = 0 to items.Count() - 1
        d = m.dots.createChild("Poster")
        d.uri = "pkg:/images/dot.png"
        d.width = 14
        d.height = 14
        d.translation = [i * 26, 0]
    end for
    showIndex(0)
    restartTimer()
end sub

sub showIndex(i as Integer)
    items = m.top.items
    if items = invalid then return
    n = items.Count()
    if n = 0 then return
    i = ((i mod n) + n) mod n
    m.top.index = i
    item = items[i]

    m.kindLabel.text = Ui_kindLabel(Utils_toStr(item.kind))
    m.titleLabel.text = Utils_toStr(item.title)
    m.overviewLabel.text = Utils_toStr(item.overview)

    rating = Utils_toStr(item.rating)
    metaX = 0
    if rating <> ""
        m.star.visible = true
        m.ratingLabel.visible = true
        m.ratingLabel.text = rating
        metaX = 38 + m.ratingLabel.boundingRect().width + 28
    else
        m.star.visible = false
        m.ratingLabel.visible = false
    end if
    parts = []
    if Utils_toStr(item.year) <> "" then parts.Push(item.year)
    if Utils_toStr(item.resolution) <> "" then parts.Push(item.resolution)
    if Utils_toInt(item.episodeCount) > 0 then parts.Push(Utils_toInt(item.episodeCount).ToStr() + " episódios")
    m.metaLabel.text = parts.Join("   •   ")
    m.metaLabel.translation = [metaX, 0]

    for d = 0 to m.dots.getChildCount() - 1
        dot = m.dots.getChild(d)
        if d = i
            dot.blendColor = "0xE50914FF"
            dot.width = 34
        else
            dot.blendColor = "0x808080FF"
            dot.width = 14
        end if
        dot.translation = [dotX(d, i), 0]
    end for

    m.top.currentItem = item
end sub

' Posição dos pontos (o ponto ativo é mais largo)
function dotX(d as Integer, active as Integer) as Integer
    x = d * 26
    if d > active then x = x + 20
    return x
end function

sub restartTimer()
    m.timer.control = "stop"
    if not m.top.paused and m.top.items <> invalid and m.top.items.Count() > 1 then m.timer.control = "start"
end sub

sub onPaused()
    restartTimer()
end sub

sub onTimer()
    showIndex(m.top.index + 1)
end sub

sub onFocusChanged()
    if m.top.hasFocus() then focusButton(m.focusIndex)
end sub

sub focusButton(i as Integer)
    m.focusIndex = i
    if i = 0
        m.playBtn.setFocus(true)
    else
        m.infoBtn.setFocus(true)
    end if
end sub

sub onPlay()
    m.top.action = { name: "play", item: m.top.currentItem }
end sub

sub onInfo()
    m.top.action = { name: "info", item: m.top.currentItem }
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if key = "left"
        if m.focusIndex = 1
            focusButton(0)
        else
            showIndex(m.top.index - 1)
            restartTimer()
        end if
        return true
    else if key = "right"
        if m.focusIndex = 0
            focusButton(1)
        else
            showIndex(m.top.index + 1)
            restartTimer()
        end if
        return true
    else if key = "rewind"
        showIndex(m.top.index - 1)
        restartTimer()
        return true
    else if key = "fastforward"
        showIndex(m.top.index + 1)
        restartTimer()
        return true
    end if
    return false
end function
