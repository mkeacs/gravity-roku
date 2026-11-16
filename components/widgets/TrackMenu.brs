sub init()
    m.audioList = m.top.findNode("audioList")
    m.subtitleList = m.top.findNode("subtitleList")
    m.audioList.observeField("itemSelected", "onAudioSelected")
    m.subtitleList.observeField("itemSelected", "onSubtitleSelected")
    m.top.visible = false
    m.hasAudio = false
end sub

' args: { audio: [nomes], audioIndex, subtitles: [nomes], subtitleIndex (-1 = desligada) }
function open(args as Object) as Boolean
    audio = args.audio
    if not Utils_isArray(audio) then audio = []
    subs = args.subtitles
    if not Utils_isArray(subs) then subs = []
    audioIndex = Utils_toInt(args.audioIndex)
    subIndex = Utils_toInt(args.subtitleIndex)

    m.hasAudio = audio.Count() > 0
    root = CreateObject("roSGNode", "ContentNode")
    if not m.hasAudio
        c = root.createChild("ContentNode")
        c.title = "Faixa padrão"
    end if
    for i = 0 to audio.Count() - 1
        c = root.createChild("ContentNode")
        c.title = mark(audio[i], i = audioIndex)
    end for
    m.audioList.content = root

    root = CreateObject("roSGNode", "ContentNode")
    c = root.createChild("ContentNode")
    c.title = mark("Desligadas", subIndex < 0)
    for i = 0 to subs.Count() - 1
        c = root.createChild("ContentNode")
        c.title = mark(subs[i], i = subIndex)
    end for
    m.subtitleList.content = root

    if audioIndex >= 0 and audioIndex < audio.Count() then m.audioList.jumpToItem = audioIndex
    m.subtitleList.jumpToItem = subIndex + 1
    m.top.visible = true
    if subs.Count() > 0
        m.subtitleList.setFocus(true)
    else
        m.audioList.setFocus(true)
    end if
    return true
end function

function mark(text as Dynamic, active as Boolean) as String
    if active then return "• " + Utils_toStr(text)
    return "   " + Utils_toStr(text)
end function

sub onAudioSelected()
    if m.hasAudio then m.top.selection = { kind: "audio", index: m.audioList.itemSelected }
    hide()
end sub

sub onSubtitleSelected()
    m.top.selection = { kind: "subtitle", index: m.subtitleList.itemSelected - 1 }
    hide()
end sub

sub hide()
    m.top.visible = false
    m.top.closed = true
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if key = "back" or key = "options"
        hide()
        return true
    else if key = "right" and m.audioList.hasFocus()
        m.subtitleList.setFocus(true)
        return true
    else if key = "left" and m.subtitleList.hasFocus()
        m.audioList.setFocus(true)
        return true
    end if
    return true
end function
