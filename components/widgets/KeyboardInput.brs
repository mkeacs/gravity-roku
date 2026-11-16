sub init()
    m.kb = CreateObject("roSGNode", "DynamicKeyboard")
    if m.kb = invalid then m.kb = CreateObject("roSGNode", "Keyboard")
    m.kb.id = "kb"
    m.top.appendChild(m.kb)

    tb = m.kb.textEditBox
    if tb <> invalid then tb.maxTextLength = 256

    m.syncing = false
    m.kb.observeField("text", "onKbText")
    m.top.observeField("focusedChild", "onFocusChanged")

    rect = m.kb.boundingRect()
    m.top.kbWidth = rect.width
    m.top.kbHeight = rect.height
end sub

sub onFocusChanged()
    if m.top.hasFocus() then m.kb.setFocus(true)
end sub

sub onKbText()
    if m.syncing then return
    m.syncing = true
    m.top.text = m.kb.text
    m.syncing = false
end sub

sub onTextSet()
    if m.syncing then return
    m.syncing = true
    m.kb.text = m.top.text
    tb = m.kb.textEditBox
    if tb <> invalid then tb.cursorPosition = Len(m.top.text)
    m.syncing = false
end sub

sub onSecure()
    tb = m.kb.textEditBox
    if tb <> invalid then tb.secureMode = m.top.secure
end sub

sub onHint()
    tb = m.kb.textEditBox
    if tb <> invalid then tb.hintText = m.top.hint
end sub
