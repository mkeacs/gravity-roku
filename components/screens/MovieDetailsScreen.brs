' ============================================================
' MovieDetailsScreen.brs
' Fundo, título, título original, ano, duração, nota, gêneros, diretor,
' elenco com fotos, qualidade, idiomas de áudio e legendas.
' Botões: Assistir | Continuar de MM:SS + Começar do início.
' "Você também pode gostar": filmes da mesma categoria.
' ============================================================

sub init()
    m.backdrop = m.top.findNode("backdrop")
    m.body = m.top.findNode("body")
    m.titleLabel = m.top.findNode("titleLabel")
    m.originalLabel = m.top.findNode("originalLabel")
    m.meta = m.top.findNode("meta")
    m.star = m.top.findNode("star")
    m.ratingLabel = m.top.findNode("ratingLabel")
    m.metaLabel = m.top.findNode("metaLabel")
    m.genresLabel = m.top.findNode("genresLabel")
    m.overviewLabel = m.top.findNode("overviewLabel")
    m.infoLabel = m.top.findNode("infoLabel")
    m.buttons = m.top.findNode("buttons")
    m.playBtn = m.top.findNode("playBtn")
    m.restartBtn = m.top.findNode("restartBtn")
    m.castSection = m.top.findNode("castSection")
    m.castGroup = m.top.findNode("castGroup")
    m.related = m.top.findNode("related")
    m.loading = m.top.findNode("loading")
    m.errorView = m.top.findNode("errorView")
    m.scrollAnim = m.top.findNode("scrollAnim")
    m.scrollInterp = m.top.findNode("scrollInterp")

    m.started = false
    m.item = invalid
    m.progress = invalid
    m.area = "buttons"
    m.btnIndex = 0
    m.relatedY = 0
    m.scrolled = false

    m.playBtn.observeField("selected", "onPlay")
    m.restartBtn.observeField("selected", "onRestart")
    m.playBtn.observeField("actualWidth", "layoutButtons")
    m.related.observeField("rowItemSelected", "onRelatedSelected")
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
            ' Voltando do player: atualiza o progresso
            if m.item <> invalid then Api_run("progress.batch", { ids: [m.item.id] }, "onProgress")
            restoreFocus()
        end if
    else if state = "close"
        Api_cancelAll()
        m.related.content = invalid
        m.backdrop.uri = ""
    end if
end sub

sub load()
    p = m.top.params
    item = invalid
    if Utils_isAA(p) then item = p.item
    if not Utils_isAA(item)
        showError("Filme não encontrado.")
        return
    end if
    ' Mostra o que já se sabe enquanto carrega
    m.titleLabel.text = Utils_toStr(item.title)
    if Utils_toStr(item.backdropUrl) <> "" then m.backdrop.uri = item.backdropUrl
    m.errorView.visible = false
    m.loading.text = ""
    m.loading.visible = true
    m.top.setFocus(true)
    m.requestItem = item
    Api_run("details.movie", { id: item.id, categoryId: item.categoryId }, "onDetails")
end sub

sub onDetails(event as Object)
    r = Api_take(event)
    m.loading.visible = false
    if not r.response.ok
        showError(Api_errorMessage(r.response))
        return
    end if
    d = r.response.data
    m.item = d.item
    m.progress = d.progress
    render()
    renderRelated(d.related)
    layout()
    setArea("buttons")
end sub

sub showError(msg as String)
    m.loading.visible = false
    m.errorView.title = "Não foi possível abrir o filme"
    m.errorView.message = msg
    m.errorView.visible = true
    m.errorView.setFocus(true)
end sub

sub onErrorAction(event as Object)
    action = event.getData()
    if action = "retry"
        load()
    else if action = "settings"
        Nav_push("SettingsScreen", {})
    end if
end sub

' ---------- Renderização ----------

sub render()
    it = m.item
    if Utils_toStr(it.backdropUrl) <> "" then m.backdrop.uri = it.backdropUrl
    m.titleLabel.text = it.title
    if it.originalTitle <> "" and LCase(it.originalTitle) <> LCase(it.title)
        m.originalLabel.text = it.originalTitle
        m.originalLabel.visible = true
    else
        m.originalLabel.text = ""
        m.originalLabel.visible = false
    end if

    metaX = 0
    if it.rating <> ""
        m.star.visible = true
        m.ratingLabel.visible = true
        m.ratingLabel.text = it.rating
        metaX = 38 + m.ratingLabel.boundingRect().width + 28
    else
        m.star.visible = false
        m.ratingLabel.visible = false
    end if
    parts = []
    if it.year <> "" then parts.Push(it.year)
    dur = it.runtimeMin * 60
    if dur <= 0 then dur = it.durationSec
    if dur > 0 then parts.Push(Utils_formatDuration(dur))
    if it.resolution <> "" then parts.Push(it.resolution)
    if it.categoryName <> "" then parts.Push(it.categoryName)
    m.metaLabel.text = parts.Join("   •   ")
    m.metaLabel.translation = [metaX, 0]

    m.genresLabel.text = it.genres.Join("  •  ")
    m.overviewLabel.text = it.overview

    lines = []
    if it.director <> "" then lines.Push("Direção: " + it.director)
    audio = []
    for each a in it.audioTracks
        audio.Push(a.name)
    end for
    if audio.Count() > 0 then lines.Push("Áudio: " + uniqueJoin(audio))
    subs = []
    for each s in it.subtitleTracks
        subs.Push(s.name)
    end for
    if subs.Count() > 0 then lines.Push("Legendas: " + uniqueJoin(subs))
    m.infoLabel.text = lines.Join(chr(10))

    renderButtons()
    renderCast(it.cast)
end sub

function uniqueJoin(names as Object) as String
    seen = {}
    out = []
    for each n in names
        if n <> "" and not seen.DoesExist(n)
            seen[n] = true
            out.Push(n)
        end if
    end for
    return out.Join(", ")
end function

sub renderButtons()
    p = m.progress
    inProgress = Utils_isAA(p) and not p.completed and p.position > 10
    if inProgress
        m.playBtn.text = "Continuar de " + Utils_formatClock(p.position)
        m.restartBtn.visible = true
    else
        m.playBtn.text = "Assistir"
        m.restartBtn.visible = false
        if m.btnIndex = 1 then m.btnIndex = 0
    end if
    layoutButtons()
end sub

sub layoutButtons()
    m.restartBtn.translation = [m.playBtn.actualWidth + 24, 0]
end sub

sub renderCast(cast as Object)
    m.castGroup.removeChildrenIndex(m.castGroup.getChildCount(), 0)
    if not Utils_isArray(cast) or cast.Count() = 0
        m.castSection.visible = false
        return
    end if
    font = Ui_font(22, false)
    x = 0
    for each c in cast
        if x < 1700
            bg = m.castGroup.createChild("Rectangle")
            bg.translation = [x, 0]
            bg.width = 92
            bg.height = 138
            bg.color = "0x262626FF"
            if c.photoUrl <> ""
                ph = m.castGroup.createChild("Poster")
                ph.translation = [x, 0]
                ph.width = 92
                ph.height = 138
                ph.loadWidth = 92
                ph.loadHeight = 138
                ph.loadDisplayMode = "scaleToZoom"
                ph.uri = c.photoUrl
            end if
            lbl = m.castGroup.createChild("Label")
            lbl.font = font
            lbl.color = "0xD0D0D0FF"
            lbl.translation = [x - 14, 146]
            lbl.width = 120
            lbl.horizAlign = "center"
            lbl.wrap = true
            lbl.maxLines = 2
            lbl.text = c.name
            x = x + 140
        end if
    end for
    m.castSection.visible = true
end sub

sub renderRelated(items as Object)
    if not Utils_isArray(items) or items.Count() = 0
        m.related.visible = false
        m.related.content = invalid
        return
    end if
    root = CreateObject("roSGNode", "ContentNode")
    row = root.createChild("ContentNode")
    row.title = "Você também pode gostar"
    row.appendChildren(Content_itemsToNodes(items))
    m.related.content = root
    m.related.visible = true
end sub

' Posiciona os blocos conforme a altura real dos textos
sub layout()
    y = 150 + m.titleLabel.boundingRect().height + 6
    if m.originalLabel.visible
        m.originalLabel.translation = [100, y]
        y = y + 40
    end if
    y = y + 12
    m.meta.translation = [100, y]
    y = y + 50
    if m.genresLabel.text <> ""
        m.genresLabel.translation = [100, y]
        y = y + 44
    end if
    y = y + 8
    m.overviewLabel.translation = [100, y]
    if m.overviewLabel.text <> "" then y = y + m.overviewLabel.boundingRect().height + 22
    if m.infoLabel.text <> ""
        m.infoLabel.translation = [100, y]
        y = y + m.infoLabel.boundingRect().height + 30
    end if
    if y < 640 then y = 640
    m.buttons.translation = [100, y]
    y = y + 120
    if m.castSection.visible
        m.castSection.translation = [100, y]
        y = y + 270
    end if
    m.relatedY = y
    m.related.translation = [100, y]
end sub

' ---------- Foco ----------

sub setArea(area as String)
    m.area = area
    if area = "related" and m.related.visible
        scrollTo(-(m.relatedY - 560))
        m.related.setFocus(true)
    else
        m.area = "buttons"
        scrollTo(0)
        if m.btnIndex = 1 and m.restartBtn.visible
            m.restartBtn.setFocus(true)
        else
            m.btnIndex = 0
            m.playBtn.setFocus(true)
        end if
    end if
end sub

sub scrollTo(y as Integer)
    if y > 0 then y = 0
    current = m.body.translation
    if current[1] = y then return
    m.scrollAnim.control = "stop"
    m.scrollInterp.keyValue = [[0, current[1]], [0, y]]
    m.scrollAnim.control = "start"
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

' ---------- Ações ----------

sub onPlay()
    if m.item = invalid then return
    Nav_push("PlayerScreen", { id: m.item.id, startOver: false })
end sub

sub onRestart()
    if m.item = invalid then return
    Nav_push("PlayerScreen", { id: m.item.id, startOver: true })
end sub

sub onProgress(event as Object)
    r = Api_take(event)
    if not r.response.ok or m.item = invalid then return
    p = r.response.data.progress[m.item.id]
    if Utils_isAA(p) then m.progress = p
    renderButtons()
    if m.area = "buttons" then setArea("buttons")
end sub

sub onRelatedSelected(event as Object)
    sel = event.getData()
    row = m.related.content.getChild(sel[0])
    if row = invalid then return
    node = row.getChild(sel[1])
    if node = invalid then return
    Nav_push("MovieDetailsScreen", { item: node.payload })
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.loading.visible or m.errorView.visible then return false
    if m.area = "buttons"
        if key = "right" and m.btnIndex = 0 and m.restartBtn.visible
            m.btnIndex = 1
            m.restartBtn.setFocus(true)
            return true
        else if key = "left" and m.btnIndex = 1
            m.btnIndex = 0
            m.playBtn.setFocus(true)
            return true
        else if key = "down" and m.related.visible
            setArea("related")
            return true
        end if
    else if m.area = "related"
        if key = "up" or key = "back"
            setArea("buttons")
            return true
        end if
    end if
    return false
end function
