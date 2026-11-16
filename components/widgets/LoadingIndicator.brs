sub init()
    m.spinner = m.top.findNode("spinner")
    m.spinner.poster.uri = "pkg:/images/spinner.png"
    m.spinner.poster.width = 96
    m.spinner.poster.height = 96
    m.top.observeField("visible", "onVisible")
    onVisible()
end sub

sub onVisible()
    if m.top.visible
        m.spinner.control = "start"
    else
        m.spinner.control = "stop"
    end if
end sub
