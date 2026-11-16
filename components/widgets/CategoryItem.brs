sub init()
    m.root = m.top.findNode("root")
    m.bg = m.top.findNode("bg")
    m.bar = m.top.findNode("bar")
    m.label = m.top.findNode("label")
end sub

sub onSize()
    w = m.top.width
    h = m.top.height
    m.bg.width = w
    m.bg.height = h
    m.bar.height = h
    m.label.translation = [20, 0]
    m.label.width = w - 40
    m.label.height = h
    m.root.scaleRotateCenter = [w / 2, h / 2]
end sub

sub onContent()
    c = m.top.itemContent
    if c <> invalid then m.label.text = c.title
end sub

sub onFocus()
    p = m.top.focusPercent
    if not m.top.gridHasFocus then p = 0
    s = 1 + 0.05 * p
    m.root.scale = [s, s]
    if p > 0.5
        m.bg.color = "0xE50914FF"
        m.bar.color = "0xFFFFFFFF"
    else
        m.bg.color = "0x262626FF"
        m.bar.color = "0xE50914FF"
    end if
end sub
