sub init()
    m.titleLabel = m.top.findNode("titleLabel")
    m.countLabel = m.top.findNode("countLabel")
    m.playBtn = m.top.findNode("playBtn")
    m.cancelBtn = m.top.findNode("cancelBtn")
    m.tick = m.top.findNode("tick")
    m.playBtn.observeField("selected", "onPlay")
    m.cancelBtn.observeField("selected", "onCancel")
    m.tick.observeField("fire", "onTick")
    m.top.visible = false
    m.remaining = 0
end sub

function start(args as Object) as Boolean
    m.titleLabel.text = Utils_toStr(args.title)
    m.remaining = Utils_toInt(args.seconds)
    if m.remaining <= 0 then m.remaining = 10
    updateCount()
    m.top.visible = true
    m.playBtn.setFocus(true)
    m.tick.control = "start"
    return true
end function

function cancelCountdown(args = invalid as Dynamic) as Boolean
    m.tick.control = "stop"
    m.top.visible = false
    return true
end function

sub updateCount()
    if m.remaining = 1
        m.countLabel.text = "Começa em 1 segundo"
    else
        m.countLabel.text = "Começa em " + m.remaining.ToStr() + " segundos"
    end if
end sub

sub onTick()
    m.remaining = m.remaining - 1
    if m.remaining <= 0
        finish("play")
    else
        updateCount()
    end if
end sub

sub finish(result as String)
    cancelCountdown()
    m.top.result = result
end sub

sub onPlay()
    finish("play")
end sub

sub onCancel()
    finish("cancel")
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if key = "back"
        finish("cancel")
        return true
    else if key = "right" and m.playBtn.hasFocus()
        m.cancelBtn.setFocus(true)
        return true
    else if key = "left" and m.cancelBtn.hasFocus()
        m.playBtn.setFocus(true)
        return true
    end if
    return true
end function
