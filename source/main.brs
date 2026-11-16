' ============================================================
' main.brs - ponto de entrada do app Gravity
' Cria a tela SceneGraph, registra os campos globais e mantém o
' loop de eventos até o usuário sair.
' ============================================================

sub Main(args as Dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)

    ' Campos globais (precisam existir antes da criação da cena)
    g = screen.GetGlobalNode()
    g.addField("nav", "assocarray", true)          ' pedidos de navegação {action, screen, params}
    g.addField("toast", "string", true)            ' mensagem rápida no rodapé
    g.addField("authExpired", "boolean", true)     ' sessão expirou (401) -> tela de login

    scene = screen.CreateScene("MainScene")
    screen.Show()
    scene.observeField("exitApp", port)

    while true
        msg = wait(0, port)
        msgType = type(msg)
        if msgType = "roSGScreenEvent"
            if msg.IsScreenClosed() then return
        else if msgType = "roSGNodeEvent"
            if msg.GetField() = "exitApp" and msg.GetData() = true
                screen.Close()
                return
            end if
        end if
    end while
end sub
