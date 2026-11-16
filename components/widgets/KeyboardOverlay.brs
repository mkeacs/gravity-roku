sub init()
    m.titleLabel = m.top.findNode("titleLabel")
    m.kbInput = m.top.findNode("kbInput")
    m.okBtn = m.top.findNode("okBtn")
    m.cancelBtn = m.top.findNode("cancelBtn")
    m.okBtn.observeField("selected", "onOk")
    m.cancelBtn.observeField("selected", "onCancel")
    m.top.visible = false

    kbW = m.kbInput.kbWidth
    kbH = m.kbInput.kbHeight
    if kbW <= 0 then kbW = 1500
    if kbH <= 0 then kbH = 520
    kbY = 190
    m.kbInput.translation = [(1920 - kbW) / 2, kbY]
    btnY = kbY + kbH + 50
    if btnY > 940 then btnY = 940
    m.okBtn.translation = [640, btnY]
    m.cancelBtn.translation = [980, btnY]
end sub

function open(args as Object) as Boolean
    m.titleLabel.text = Utils_toStr(args.title)
    m.kbInput.secure = Utils_isTrue(args.secure)
    m.kbInput.text = Utils_toStr(args.text)
    m.top.visible = true
    m.kbInput.setFocus(true)
    return true
end function

sub finish(action as String)
    m.top.visible = false
    m.top.result = { action: action, text: m.kbInput.text }
end sub

sub onOk()
    finish("ok")
end sub

sub onCancel()
    finish("cancel")
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if key = "back"
        finish("cancel")
        return true
    else if key = "play"
        finish("ok")
        return true
    else if key = "down" and m.kbInput.isInFocusChain()
        m.okBtn.setFocus(true)
        return true
    else if key = "up" and (m.okBtn.hasFocus() or m.cancelBtn.hasFocus())
        m.kbInput.setFocus(true)
        return true
    else if key = "right" and m.okBtn.hasFocus()
        m.cancelBtn.setFocus(true)
        return true
    else if key = "left" and m.cancelBtn.hasFocus()
        m.okBtn.setFocus(true)
        return true
    end if
    return false
end function
