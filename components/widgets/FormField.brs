sub init()
    m.caption = m.top.findNode("captionLabel")
    m.border = m.top.findNode("border")
    m.box = m.top.findNode("box")
    m.valueLabel = m.top.findNode("valueLabel")
    m.top.observeField("focusedChild", "render")
    render()
end sub

sub render()
    w = m.top.width
    m.caption.text = m.top.caption
    m.border.width = w
    m.box.width = w - 6
    m.valueLabel.width = w - 48

    value = m.top.value
    if value = ""
        m.valueLabel.text = m.top.placeholder
        m.valueLabel.color = "0x808080FF"
    else
        if m.top.secure
            masked = ""
            for i = 1 to Len(value)
                masked = masked + "•"
            end for
            m.valueLabel.text = masked
        else
            m.valueLabel.text = value
        end if
        m.valueLabel.color = "0xFFFFFFFF"
    end if

    if m.top.hasFocus()
        m.border.color = "0xE50914FF"
        m.box.color = "0x2B2B2BFF"
        m.caption.color = "0xFFFFFFFF"
    else
        m.border.color = "0x333333FF"
        m.box.color = "0x222222FF"
        m.caption.color = "0xB3B3B3FF"
    end if
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if press and key = "OK"
        m.top.selected = true
        return true
    end if
    return false
end function
