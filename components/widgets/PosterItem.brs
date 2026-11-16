sub init()
    m.root = m.top.findNode("root")
    m.frame = m.top.findNode("frame")
    m.card = m.top.findNode("card")
    m.placeholder = m.top.findNode("placeholder")
    m.poster = m.top.findNode("poster")
    m.logo = m.top.findNode("logo")
    m.channelName = m.top.findNode("channelName")
    m.resBadge = m.top.findNode("resBadge")
    m.resBg = m.top.findNode("resBg")
    m.resLabel = m.top.findNode("resLabel")
    m.ratingBadge = m.top.findNode("ratingBadge")
    m.ratingBg = m.top.findNode("ratingBg")
    m.ratingLabel = m.top.findNode("ratingLabel")
    m.epBadge = m.top.findNode("epBadge")
    m.epBg = m.top.findNode("epBg")
    m.epLabel = m.top.findNode("epLabel")
    m.progressBg = m.top.findNode("progressBg")
    m.progressFill = m.top.findNode("progressFill")
    m.titleLabel = m.top.findNode("titleLabel")
    m.w = 0
    m.h = 0
end sub

sub onSize()
    w = m.top.width
    h = m.top.height
    if w <= 0 or h <= 0 then return
    if w = m.w and h = m.h then return
    m.w = w
    m.h = h

    m.root.scaleRotateCenter = [w / 2, h / 2]
    m.frame.translation = [-5, -5]
    m.frame.width = w + 10
    m.frame.height = h + 10
    m.card.width = w
    m.card.height = h
    m.placeholder.translation = [14, 0]
    m.placeholder.width = w - 28
    m.placeholder.height = h

    ' Sempre carregar a imagem no tamanho exibido (economia de memória)
    m.poster.width = w
    m.poster.height = h
    m.poster.loadWidth = w
    m.poster.loadHeight = h

    m.logo.translation = [24, 16]
    m.logo.width = w - 48
    m.logo.height = h - 80
    m.logo.loadWidth = w - 48
    m.logo.loadHeight = h - 80
    m.channelName.translation = [10, h - 60]
    m.channelName.width = w - 20
    m.channelName.height = 52

    m.progressBg.translation = [0, h - 8]
    m.progressBg.width = w
    m.progressFill.translation = [0, h - 8]
    m.titleLabel.translation = [0, h + 14]
    m.titleLabel.width = w
    m.titleLabel.height = 34
    applyContent()
end sub

sub applyContent()
    c = m.top.itemContent
    if c = invalid or m.w = 0 then return
    w = m.w
    h = m.h
    kind = c.itemKind

    m.resBadge.visible = false
    m.ratingBadge.visible = false
    m.epBadge.visible = false
    m.progressBg.visible = false
    m.progressFill.visible = false

    if kind = "loading"
        m.poster.uri = ""
        m.poster.visible = false
        m.logo.visible = false
        m.channelName.visible = false
        m.placeholder.text = ""
        m.titleLabel.text = ""
        m.card.color = "0x1E1E1EFF"
        return
    end if
    m.card.color = "0x262626FF"
    m.titleLabel.text = c.title

    if kind = "channel"
        m.poster.uri = ""
        m.poster.visible = false
        m.placeholder.text = ""
        m.logo.visible = true
        m.logo.uri = c.logoUri
        m.channelName.visible = true
        m.channelName.text = c.title
        return
    end if

    m.logo.visible = false
    m.logo.uri = ""
    m.channelName.visible = false
    m.placeholder.text = c.title
    m.poster.visible = true
    m.poster.uri = c.posterUri

    if c.resolutionText <> ""
        m.resLabel.text = c.resolutionText
        m.resBg.width = m.resLabel.boundingRect().width + 16
        m.resBadge.visible = true
    end if

    if c.ratingText <> ""
        m.ratingLabel.text = c.ratingText
        bw = 30 + m.ratingLabel.boundingRect().width + 8
        m.ratingBg.width = bw
        m.ratingBadge.translation = [w - bw - 8, 8]
        m.ratingBadge.visible = true
    end if

    if (c.mediaKind = "series" or c.mediaKind = "novela") and c.episodeTotal > 0
        if c.episodeTotal = 1
            m.epLabel.text = "1 EPISÓDIO"
        else
            m.epLabel.text = c.episodeTotal.ToStr() + " EPISÓDIOS"
        end if
        m.epBg.width = m.epLabel.boundingRect().width + 16
        m.epBadge.translation = [8, h - 46]
        m.epBadge.visible = true
    else if c.subtitleText <> ""
        m.epLabel.text = c.subtitleText
        m.epBg.width = m.epLabel.boundingRect().width + 16
        if m.epBg.width > w - 16 then m.epBg.width = w - 16
        m.epBadge.translation = [8, h - 46]
        m.epBadge.visible = true
    end if

    pct = c.progressPct
    if pct > 0
        if pct > 1 then pct = 1
        m.progressBg.visible = true
        m.progressFill.visible = true
        fill = Int(w * pct)
        if fill < 6 then fill = 6
        m.progressFill.width = fill
    end if
end sub

sub onFocus()
    p = m.top.focusPercent
    if not (m.top.rowListHasFocus or m.top.gridHasFocus) then p = 0
    s = 1 + 0.06 * p
    m.root.scale = [s, s]
    m.frame.opacity = p
    m.titleLabel.opacity = p
end sub
