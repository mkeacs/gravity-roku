sub init()
    m.bg = m.top.findNode("bg")
    m.focusBar = m.top.findNode("focusBar")
    m.initials = m.top.findNode("initials")
    m.logo = m.top.findNode("logo")
    m.nameLabel = m.top.findNode("nameLabel")
    m.groupLabel = m.top.findNode("groupLabel")
    m.nowLabel = m.top.findNode("nowLabel")
    m.nextLabel = m.top.findNode("nextLabel")
end sub

sub onSize()
    w = m.top.width
    h = m.top.height
    m.bg.width = w
    m.bg.height = h
    m.focusBar.height = h
    m.nowLabel.width = w - 810
    m.nextLabel.width = w - 810
end sub

sub onContent()
    c = m.top.itemContent
    if c = invalid then return
    m.nameLabel.text = c.title
    m.groupLabel.text = c.subtitleText
    m.initials.text = initialsOf(c.title)
    m.logo.uri = c.logoUri
    m.nowLabel.text = c.nowText
    m.nextLabel.text = c.nextText
end sub

' "TV Globo Brasilia" -> "TG"
function initialsOf(name as String) as String
    out = ""
    for each word in name.Split(" ")
        if Len(out) < 2 and word <> "" and word <> "-" and Left(word, 1) <> "("
            out = out + UCase(Left(word, 1))
        end if
    end for
    return out
end function

sub onFocus()
    p = m.top.focusPercent
    if not m.top.gridHasFocus then p = 0
    m.focusBar.opacity = p
    if p > 0.5
        m.bg.color = "0x2E2E2EFF"
    else
        m.bg.color = "0x1A1A1AFF"
    end if
end sub
