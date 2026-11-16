sub init()
    m.retryBtn = m.top.findNode("retryBtn")
    m.settingsBtn = m.top.findNode("settingsBtn")
    m.retryBtn.observeField("selected", "onRetry")
    m.settingsBtn.observeField("selected", "onSettings")
    m.top.observeField("focusedChild", "onFocusChanged")
    layoutButtons()
end sub

sub layoutButtons()
    if m.top.showSettings
        m.settingsBtn.visible = true
        m.retryBtn.translation = [570, 660]
    else
        m.settingsBtn.visible = false
        m.retryBtn.translation = [780, 660]
    end if
end sub

sub onFocusChanged()
    if m.top.hasFocus() then m.retryBtn.setFocus(true)
end sub

sub onRetry()
    m.top.action = "retry"
end sub

sub onSettings()
    m.top.action = m.top.secondaryAction
end sub

sub onSecondaryText()
    m.settingsBtn.text = m.top.secondaryText
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if key = "right" and m.top.showSettings and m.retryBtn.hasFocus()
        m.settingsBtn.setFocus(true)
        return true
    else if key = "left" and m.settingsBtn.hasFocus()
        m.retryBtn.setFocus(true)
        return true
    end if
    return false
end function
