sub init()
    m.bg = m.top.findNode("bg")
    m.focusBar = m.top.findNode("focusBar")
    m.thumb = m.top.findNode("thumb")
    m.progressBg = m.top.findNode("progressBg")
    m.progressFill = m.top.findNode("progressFill")
    m.titleLabel = m.top.findNode("titleLabel")
    m.durationLabel = m.top.findNode("durationLabel")
    m.statusLabel = m.top.findNode("statusLabel")
    m.overviewLabel = m.top.findNode("overviewLabel")
    m.w = 0
end sub

sub onSize()
    w = m.top.width
    h = m.top.height
    if w <= 0 then return
    m.w = w
    m.bg.width = w
    m.bg.height = h
    m.focusBar.height = h
    m.titleLabel.width = w - 344 - 220
    m.durationLabel.translation = [w - 220, 18]
    m.durationLabel.width = 190
    m.statusLabel.translation = [w - 220, 56]
    m.overviewLabel.width = w - 344 - 40
    onContent()
end sub

sub onContent()
    c = m.top.itemContent
    if c = invalid or m.w = 0 then return
    m.titleLabel.text = c.numberText + ". " + c.title
    m.durationLabel.text = c.durationText
    m.overviewLabel.text = c.overviewText
    m.thumb.uri = c.thumbUri
    m.statusLabel.text = c.subtitleText

    pct = c.progressPct
    if pct > 0
        if pct > 1 then pct = 1
        m.progressBg.visible = true
        m.progressFill.visible = true
        fill = Int(294 * pct)
        if fill < 6 then fill = 6
        m.progressFill.width = fill
    else
        m.progressBg.visible = false
        m.progressFill.visible = false
    end if
end sub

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
