' ============================================================
' Content.brs - converte modelos internos em ContentNodes.
' ============================================================

function Content_media(item as Object) as Object
    n = CreateObject("roSGNode", "MediaContent")
    n.id = Utils_toStr(item.id)
    n.title = Utils_toStr(item.title)
    n.itemKind = "media"
    n.mediaKind = Utils_toStr(item.kind)
    n.posterUri = Utils_toStr(item.posterUrl)
    n.backdropUri = Utils_toStr(item.backdropUrl)
    n.ratingText = Utils_toStr(item.rating)
    n.resolutionText = Utils_toStr(item.resolution)
    n.yearText = Utils_toStr(item.year)
    n.subtitleText = Utils_toStr(item.subtitle)
    n.episodeTotal = Utils_toInt(item.episodeCount)
    n.progressPct = Utils_toFloat(item.progress)
    n.payload = item
    return n
end function

function Content_channel(ch as Object) as Object
    n = CreateObject("roSGNode", "MediaContent")
    n.id = Utils_toStr(ch.id)
    n.title = Utils_toStr(ch.title)
    n.itemKind = "channel"
    n.mediaKind = "channel"
    n.logoUri = Utils_toStr(ch.logoUrl)
    n.subtitleText = Utils_toStr(ch.group)
    n.payload = ch
    return n
end function

' Linhas de programação (guia). Sem dados -> textos vazios.
sub Content_applyGuide(n as Object, entry as Dynamic)
    n.nowText = ""
    n.nextText = ""
    if not Utils_isAA(entry) then return
    if Utils_isAA(entry.now) then n.nowText = "AGORA   " + Content_programLine(entry.now)
    if Utils_isAA(entry.upcoming) then n.nextText = "A SEGUIR   " + Content_programLine(entry.upcoming)
end sub

function Content_programLine(p as Object) as String
    times = Utils_toStr(p.startText)
    if times <> "" and Utils_toStr(p.endText) <> "" then times = times + " - " + p.endText
    if times <> "" then return times + "   " + Utils_toStr(p.title)
    return Utils_toStr(p.title)
end function

function Content_episode(ep as Object) as Object
    n = CreateObject("roSGNode", "MediaContent")
    n.id = Utils_toStr(ep.id)
    n.title = Utils_toStr(ep.title)
    n.itemKind = "episode"
    n.mediaKind = "episode"
    n.thumbUri = Utils_toStr(ep.thumbUrl)
    n.overviewText = Utils_toStr(ep.overview)
    n.durationText = Utils_formatDuration(Utils_toInt(ep.durationSec))
    n.numberText = Utils_toInt(ep.episode).ToStr()
    n.resolutionText = Utils_toStr(ep.resolution)
    n.progressPct = Utils_toFloat(ep.progress)
    if Utils_isTrue(ep.completed)
        n.subtitleText = "ASSISTIDO"
        n.progressPct = 1.0
    end if
    n.payload = ep
    return n
end function

function Content_category(cat as Object) as Object
    n = CreateObject("roSGNode", "MediaContent")
    n.id = Utils_toStr(cat.id)
    n.title = Utils_toStr(cat.name)
    n.itemKind = "category"
    n.payload = cat
    return n
end function

function Content_loading() as Object
    n = CreateObject("roSGNode", "MediaContent")
    n.itemKind = "loading"
    return n
end function

function Content_itemsToNodes(items as Object) as Object
    nodes = []
    for each it in items
        if Utils_isAA(it)
            if it.kind = "channel"
                nodes.Push(Content_channel(it))
            else
                nodes.Push(Content_media(it))
            end if
        end if
    end for
    return nodes
end function

' Section -> RowContent (fileira do RowList)
function Content_row(section as Object) as Object
    row = CreateObject("roSGNode", "RowContent")
    row.title = Utils_toStr(section.title)
    row.sectionId = Utils_toStr(section.id)
    row.rowType = Utils_toStr(section.rowType)
    if Utils_isArray(section.items)
        row.loadState = "loaded"
        row.appendChildren(Content_itemsToNodes(section.items))
    else
        row.loadState = "idle"
        if Utils_isAA(section.lazy)
            row.lazyOp = Utils_toStr(section.lazy.op)
            row.lazyParams = section.lazy.params
        end if
        for i = 1 to 7
            row.appendChild(Content_loading())
        end for
    end if
    return row
end function
