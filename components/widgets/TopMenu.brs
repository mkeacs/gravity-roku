sub init()
    m.labelsGroup = m.top.findNode("labels")
    m.underline = m.top.findNode("underline")
    m.labels = []
    m.positions = []
    m.index = 0
    m.hadFocus = false
    m.font = Ui_font(30, true)
    m.top.observeField("focusedChild", "onFocusChanged")
end sub

sub build()
    m.labelsGroup.removeChildrenIndex(m.labelsGroup.getChildCount(), 0)
    m.labels = []
    m.positions = []
    x = 0
    for each it in m.top.items
        lbl = m.labelsGroup.createChild("Label")
        lbl.font = m.font
        lbl.text = Utils_toStr(it.title)
        lbl.translation = [x, 0]
        w = lbl.boundingRect().width
        m.labels.Push(lbl)
        m.positions.Push({ x: x, w: w })
        x = x + w + 46
    end for
    m.index = activeIndex()
    refresh()
end sub

function activeIndex() as Integer
    items = m.top.items
    for i = 0 to items.Count() - 1
        if items[i].id = m.top.activeId then return i
    end for
    return 0
end function

sub onFocusChanged()
    if m.top.hasFocus() and not m.hadFocus then m.index = activeIndex()
    m.hadFocus = m.top.hasFocus()
    refresh()
end sub

sub refresh()
    if m.labels.Count() = 0 then return
    focused = m.top.hasFocus()
    active = activeIndex()
    for i = 0 to m.labels.Count() - 1
        lbl = m.labels[i]
        if focused and i = m.index
            lbl.color = "0xFFFFFFFF"
        else if not focused and i = active
            lbl.color = "0xFFFFFFFF"
        else
            lbl.color = "0x9A9A9AFF"
        end if
    end for
    target = active
    if focused then target = m.index
    slot = m.positions[target]
    m.underline.translation = [slot.x, 46]
    m.underline.width = slot.w
    if focused
        m.underline.color = "0xFFFFFFFF"
    else
        m.underline.color = "0xE50914FF"
    end if
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    count = m.labels.Count()
    if key = "left"
        if m.index > 0
            m.index = m.index - 1
            refresh()
            m.top.focusedId = m.top.items[m.index].id
        end if
        return true
    else if key = "right"
        if m.index < count - 1
            m.index = m.index + 1
            refresh()
            m.top.focusedId = m.top.items[m.index].id
        end if
        return true
    else if key = "OK"
        if count > 0 then m.top.selected = m.top.items[m.index].id
        return true
    end if
    return false
end function
