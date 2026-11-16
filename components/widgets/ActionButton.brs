sub init()
    m.bg = m.top.findNode("bg")
    m.icon = m.top.findNode("icon")
    m.label = m.top.findNode("label")
    m.top.observeField("focusedChild", "render")
    render()
end sub

sub onFontSize()
    m.label.font = Ui_font(m.top.fontSize, true)
    render()
end sub

sub render()
    focused = m.top.hasFocus()
    h = m.top.height
    m.label.text = m.top.text

    ' Mede o texto
    m.label.width = 0
    m.label.height = 0
    textW = m.label.boundingRect().width

    hasIcon = (m.top.iconUri <> "")
    iconW = 0
    gap = 0
    if hasIcon
        iconW = 32
        gap = 14
    end if
    contentW = iconW + gap + textW

    w = m.top.width
    if m.top.autoWidth then w = contentW + 80
    m.top.actualWidth = w

    m.bg.width = w
    m.bg.height = h
    startX = (w - contentW) / 2
    m.icon.visible = hasIcon
    if hasIcon
        m.icon.uri = m.top.iconUri
        m.icon.translation = [startX, (h - 32) / 2]
    end if
    m.label.translation = [startX + iconW + gap, 0]
    m.label.width = textW + 2
    m.label.height = h

    if focused
        m.bg.color = "0xFFFFFFFF"
        m.label.color = "0x000000FF"
        m.icon.blendColor = "0x000000FF"
    else
        if m.top.variant = "primary"
            m.bg.color = "0xE50914FF"
        else
            m.bg.color = "0x6D6D6E99"
        end if
        m.label.color = "0xFFFFFFFF"
        m.icon.blendColor = "0xFFFFFFFF"
    end if
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if press and key = "OK"
        m.top.selected = true
        return true
    end if
    return false
end function
