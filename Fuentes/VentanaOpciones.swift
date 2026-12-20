import AppKit

/// Ventana con las mismas opciones del menú de la hojita. Aparece cuando abres Escudero
/// desde Spotlight o el Finder, por si macOS no muestra la hojita en la barra de menús.
final class VentanaOpciones: NSObject, NSWindowDelegate {
    private static let ancho: CGFloat = 460
    private let ventana: NSWindow
    private let pila = NSStackView()
    private let emparejados = NSTextField(labelWithString: "")
    private let olvidar = NSButton(title: "Forget paired iPhones…", target: nil, action: nil)
    private let permisoIcono = NSImageView()
    private let permiso = NSTextField(labelWithString: "")
    private let darPermiso = NSButton(title: "Grant Accessibility permission…", target: nil, action: nil)
    private let copiar = NSButton(title: "Copy", target: nil, action: nil)
    private let enlace = NSTextField(labelWithString: "")
    private let cifradoIcono = NSImageView()
    private let cifradoTexto = NSTextField(wrappingLabelWithString: "")
    private let huellaNota = NSTextField(labelWithString: "Certificate fingerprint (SHA-256), to compare on your iPhone:")
    private let huella = NSTextField(labelWithString: "")
    private let inicio = NSButton(checkboxWithTitle: "Open Escudero when you log in to your Mac",
                                  target: nil, action: nil)
    private let inicioAviso = NSTextField(wrappingLabelWithString: "")
    private let desbIcono = NSImageView()
    private let desbTexto = NSTextField(wrappingLabelWithString: "")
    private let desbAviso = NSTextField(wrappingLabelWithString: "")
    private let desbSave = NSButton(title: "Save password again…", target: nil, action: nil)
    private let desbActivar = NSButton(title: "Enable…", target: nil, action: nil)
    private let desbAgregar = NSButton(title: "Add an iPhone…", target: nil, action: nil)
    private let desbEsperar = NSButton(title: "Stop waiting", target: nil, action: nil)
    private let desbTurn Off = NSButton(title: "Turn off…", target: nil, action: nil)
    private var ultimo: (iphones: Int, acceso: Bool, cifrado: Cifrado, desbloqueo: Desbloqueo)?

    /// Lo que muestra la sección «Unlock your Mac».
    struct Desbloqueo: Equatable {
        var activo = false          // la contraseña está guardada
        var esperando = false       // el Mac espera que un iPhone cree su llave
        var iphones: [String] = []  // los que tienen llave
        var aviso = ""              // lo que falta (en naranjo)
        var hayQueSave = false   // volver a guardar la contraseña (después de actualizar, o de la pausa)
    }

    /// Lo que muestra la sección «Encrypted connection».
    struct Cifrado: Equatable {
        var listo = false       // el servidor cifrado está abierto
        var solo = false        // un iPhone ya se emparejó por ella: el panel sin cifrar está apagado
        var huella = ""         // SHA-256 del certificado raíz («3F A2 91 …»)
        var error = ""
        var direccion = ""      // la dirección del panel que hay que usar en el iPhone
    }
    private var centrada = false
    var alCopy: (() -> Void)?
    var alEmparejar: (() -> Void)?
    var alOlvidar: (() -> Void)?
    var alDarPermiso: (() -> Void)?
    var alCambiarInicio: ((Bool) -> Void)?
    var alSalir: (() -> Void)?
    var alActivarDesbloqueo: (() -> Void)?      // «Enable…» y «Save password again…»
    var alAgregarIphone: (() -> Void)?
    var alDejarDeEsperar: (() -> Void)?
    var alTurn OffDesbloqueo: (() -> Void)?

    var visible: Bool { ventana.isVisible }

    init(direccion: String) {
        ventana = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 340),
                           styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        ventana.title = "Escudero"
        ventana.isReleasedWhenClosed = false
        ventana.delegate = self

        // Cabecera: el ícono de la app, el mismo que se ve en Spotlight.
        let hoja = NSImageView()
        hoja.image = NSApplication.shared.applicationIconImage
        hoja.imageScaling = .scaleProportionallyUpOrDown
        hoja.widthAnchor.constraint(equalToConstant: 44).isActive = true
        hoja.heightAnchor.constraint(equalToConstant: 44).isActive = true
        let nombre = NSTextField(labelWithString: "Escudero")
        nombre.font = .boldSystemFont(ofSize: 17)
        let donde = NSTextField(labelWithString: "The iPhone panel is available at:")
        donde.textColor = .secondaryLabelColor
        enlace.stringValue = direccion
        enlace.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        enlace.isSelectable = true
        copiar.target = self
        copiar.action = #selector(tocarCopy)
        copiar.controlSize = .small
        let cabecera = fila([hoja, columna([nombre, donde, fila([enlace, copiar], 8)], 3)], 14)

        olvidar.target = self
        olvidar.action = #selector(tocarOlvidar)
        let emparejar = NSButton(title: "Pair an iPhone…", target: self, action: #selector(tocarEmparejar))
        let iphone = columna([titulo("iPhone"), emparejados, fila([emparejar, olvidar], 8)], 6)

        darPermiso.target = self
        darPermiso.action = #selector(tocarDarPermiso)
        let acceso = columna([titulo("Accesibilidad"), fila([permisoIcono, permiso], 6), darPermiso], 6)

        inicio.target = self
        inicio.action = #selector(tocarInicio)
        inicioAviso.font = .systemFont(ofSize: 11)
        inicioAviso.textColor = .systemOrange
        inicioAviso.preferredMaxLayoutWidth = VentanaOpciones.ancho - 48
        inicioAviso.isHidden = true
        let arranque = columna([titulo("At Mac startup"), inicio, inicioAviso], 6)

        cifradoTexto.preferredMaxLayoutWidth = VentanaOpciones.ancho - 48 - 22
        cifradoIcono.setContentHuggingPriority(.required, for: .horizontal)
        huellaNota.font = .systemFont(ofSize: 11)
        huellaNota.textColor = .secondaryLabelColor
        huella.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        huella.textColor = .secondaryLabelColor
        huella.isSelectable = true
        let filaCifrado = fila([cifradoIcono, cifradoTexto], 6)
        filaCifrado.alignment = .top
        let conexion = columna([titulo("Encrypted connection"), filaCifrado, columna([huellaNota, huella], 2)], 6)

        desbTexto.preferredMaxLayoutWidth = VentanaOpciones.ancho - 48 - 22
        desbIcono.setContentHuggingPriority(.required, for: .horizontal)
        desbAviso.font = .systemFont(ofSize: 11)
        desbAviso.textColor = .systemOrange
        desbAviso.preferredMaxLayoutWidth = VentanaOpciones.ancho - 48
        for (boton, accion) in [(desbSave, #selector(tocarActivarDesbloqueo)),
                                (desbActivar, #selector(tocarActivarDesbloqueo)),
                                (desbAgregar, #selector(tocarAgregarIphone)),
                                (desbEsperar, #selector(tocarDejarDeEsperar)),
                                (desbTurn Off, #selector(tocarTurn OffDesbloqueo))] {
            boton.target = self
            boton.action = accion
        }
        let filaDesb = fila([desbIcono, desbTexto], 6)
        filaDesb.alignment = .top
        let desbloquear = columna([titulo("Unlock your Mac"), filaDesb, desbAviso, desbSave,
                                   fila([desbActivar, desbAgregar, desbEsperar, desbTurn Off], 8)], 6)

        let nota = NSTextField(wrappingLabelWithString:
            "Can't see the leaf in the menu bar? Check System Settings › Menu Bar › "
            + "“Allow in Menu Bar”. This window appears whenever you open Escudero from Spotlight.")
        nota.font = .systemFont(ofSize: 11)
        nota.textColor = .secondaryLabelColor
        nota.preferredMaxLayoutWidth = VentanaOpciones.ancho - 48

        let salir = NSButton(title: "Quit Escudero", target: self, action: #selector(tocarSalir))
        let cerrar = NSButton(title: "Close", target: self, action: #selector(tocarClose))
        cerrar.keyEquivalent = "\r"
        let relleno = NSView()
        relleno.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)
        let pie = fila([salir, relleno, cerrar], 8)

        let raya1 = NSBox()
        raya1.boxType = .separator
        let raya2 = NSBox()
        raya2.boxType = .separator
        pila.orientation = .vertical
        pila.alignment = .leading
        pila.spacing = 14
        pila.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        for v in [cabecera, raya1, iphone, acceso, arranque, conexion, desbloquear, raya2, nota, pie] {
            pila.addArrangedSubview(v)
        }
        // Ancho fijo: el NSStackView solo, al calcular su tamaño, dejaba filas pasadas del margen.
        pila.widthAnchor.constraint(equalToConstant: VentanaOpciones.ancho).isActive = true
        for v in [raya1, raya2, pie] {
            v.widthAnchor.constraint(equalTo: pila.widthAnchor, constant: -48).isActive = true
        }
        ventana.contentView = pila
    }

    /// Pone al día los iPhones emparejados, el permiso, la apertura al iniciar sesión, la conexión
    /// cifrada y el desbloqueo con Face ID. Si nada cambió, no toca la ventana.
    func refrescar(emparejados n: Int, accesibilidad: Bool, cifrado c: Cifrado,
                   inicioActivo: Bool = false, avisoInicio: String = "", desbloqueo d: Desbloqueo = Desbloqueo()) {
        // La casilla va siempre al día: si macOS no aceptó el cambio, vuelve a como está de verdad.
        inicio.state = inicioActivo ? .on : .off
        if inicioAviso.stringValue != avisoInicio {
            inicioAviso.stringValue = avisoInicio
            inicioAviso.isHidden = avisoInicio.isEmpty
            ajustarTamano()
        }
        if let u = ultimo, u.iphones == n, u.acceso == accesibilidad, u.cifrado == c, u.desbloqueo == d { return }
        ultimo = (n, accesibilidad, c, d)
        pintarDesbloqueo(d, cifrada: c.listo)
        if !c.direccion.isEmpty { enlace.stringValue = c.direccion }
        let (simbolo, color, texto): (String, NSColor, String) = {
            switch (c.listo, c.solo) {
            case (true, true):
                return ("lock.fill", .systemGreen,
                        "Activa: el iPhone usa la conexión cifrada y el panel sin cifrar quedó apagado.")
            case (true, false):
                return ("lock.open.fill", .systemOrange,
                        "Lista en el Mac, pero el iPhone aún no la usa. En el panel del iPhone abre los ajustes "
                        + "(toca a Clawd o la chispa, arriba a la izquierda) › «Activar la conexión cifrada».")
            case (false, true):
                return ("exclamationmark.triangle.fill", .systemRed,
                        "El iPhone usa la conexión cifrada, pero no pude abrirla"
                        + (c.error.isEmpty ? "" : " (\(c.error))") + ". Sal de Escudero y vuelve a abrirlo.")
            case (false, false):
                return c.error.isEmpty
                    ? ("hourglass", .secondaryLabelColor, "Preparing certificate…")
                    : ("exclamationmark.triangle.fill", .systemOrange, "No está disponible: \(c.error).")
            }
        }()
        cifradoIcono.image = NSImage(systemSymbolName: simbolo, accessibilityDescription: nil)
        cifradoIcono.contentTintColor = color
        cifradoTexto.stringValue = texto
        huella.stringValue = c.huella.split(separator: " ").prefix(16).joined(separator: " ") + " …"
        huella.isHidden = c.huella.isEmpty
        huellaNota.isHidden = c.huella.isEmpty
        emparejados.stringValue = n == 0 ? "Ningún iPhone emparejado"
                                         : n == 1 ? "1 iPhone emparejado" : "\(n) iPhones emparejados"
        olvidar.isHidden = n == 0
        permisoIcono.image = NSImage(systemSymbolName: accesibilidad ? "checkmark.circle.fill"
                                                                     : "exclamationmark.triangle.fill",
                                     accessibilityDescription: nil)
        permisoIcono.contentTintColor = accesibilidad ? .systemGreen : .systemOrange
        permiso.stringValue = accesibilidad ? "Permiso activo."
                                            : "Falta el permiso: los atajos y los títulos aún no funcionan."
        darPermiso.isHidden = accesibilidad
        ajustarTamano()
    }

    private func pintarDesbloqueo(_ d: Desbloqueo, cifrada: Bool) {
        let nombres = d.iphones.joined(separator: ", ")
        let (simbolo, color, texto): (String, NSColor, String) = {
            if !d.activo {
                return ("faceid", .secondaryLabelColor,
                        "Desbloquea el Mac desde el iPhone con Face ID. Escudero guarda tu contraseña en el llavero "
                        + "de este Mac y la escribe en la pantalla de bloqueo solo después de que el iPhone confirma "
                        + "tu cara." + (cifrada ? "" : " Necesita la conexión cifrada."))
            }
            if d.esperando {
                return ("hourglass", .systemBlue,
                        "Ahora, en el iPhone: abre Escudero y toca «Activar el desbloqueo con Face ID» (abajo, en el "
                        + "panel). It's also in the panel settings (tap Clawd). Waiting for 5 minutes.")
            }
            if d.iphones.isEmpty {
                return ("exclamationmark.triangle.fill", .systemOrange,
                        "You still need to create an access key on your iPhone: tap “Add an iPhone…” and follow the steps on your iPhone.")
            }
            return d.aviso.isEmpty
                ? ("checkmark.circle.fill", .systemGreen,
                   "Enabled for \(nombres). Con el Mac bloqueado, el panel muestra «Unlock your Mac».")
                : ("exclamationmark.triangle.fill", .systemOrange, "Enabled for \(nombres), pero something is missing:")
        }()
        desbIcono.image = NSImage(systemSymbolName: simbolo, accessibilityDescription: nil)
        desbIcono.contentTintColor = color
        desbTexto.stringValue = texto
        desbAviso.stringValue = d.aviso
        desbAviso.isHidden = !d.activo || d.aviso.isEmpty
        desbSave.isHidden = !(d.activo && d.hayQueSave)
        desbActivar.isHidden = d.activo
        desbAgregar.isHidden = !d.activo || d.esperando
        desbAgregar.title = d.iphones.isEmpty ? "Add an iPhone…" : "Add another iPhone…"
        desbEsperar.isHidden = !(d.activo && d.esperando)
        desbTurn Off.isHidden = !d.activo
    }

    func mostrar() {
        ajustarTamano()
        if !centrada {
            ventana.center()
            centrada = true
        }
        NSApp.activate()
        ventana.makeKeyAndOrderFront(nil)
    }

    /// Ajusta la ventana a lo que muestra, sin mover su borde de arriba.
    private func ajustarTamano() {
        let marco = ventana.frameRect(forContentRect: NSRect(origin: .zero, size: pila.fittingSize))
        guard marco.size != ventana.frame.size else { return }
        ventana.setFrame(NSRect(x: ventana.frame.minX, y: ventana.frame.maxY - marco.height,
                                width: marco.width, height: marco.height), display: ventana.isVisible)
    }

    /// Dibuja la ventana en un PNG sin mostrarla (para revisar cómo se ve).
    func guardarImagen(en url: URL, oscura: Bool) -> Bool {
        ventana.appearance = NSAppearance(named: oscura ? .darkAqua : .aqua)
        ajustarTamano()
        guard let marco = ventana.contentView?.superview else { return false }
        marco.layoutSubtreeIfNeeded()
        guard let rep = marco.bitmapImageRepForCachingDisplay(in: marco.bounds) else { return false }
        marco.cacheDisplay(in: marco.bounds, to: rep)
        guard let datos = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? datos.write(to: url)) != nil
    }

    private func fila(_ vistas: [NSView], _ espacio: CGFloat) -> NSStackView {
        let s = NSStackView(views: vistas)
        s.orientation = .horizontal
        s.alignment = .centerY
        s.spacing = espacio
        return s
    }

    private func columna(_ vistas: [NSView], _ espacio: CGFloat) -> NSStackView {
        let s = NSStackView(views: vistas)
        s.orientation = .vertical
        s.alignment = .leading
        s.spacing = espacio
        return s
    }

    private func titulo(_ texto: String) -> NSTextField {
        let t = NSTextField(labelWithString: texto.uppercased())
        t.font = .systemFont(ofSize: 11, weight: .semibold)
        t.textColor = .secondaryLabelColor
        return t
    }

    @objc private func tocarCopy() {
        alCopy?()
        copiar.title = "Copied"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.copiar.title = "Copy" }
    }

    @objc private func tocarEmparejar() { alEmparejar?() }
    @objc private func tocarOlvidar() { alOlvidar?() }
    @objc private func tocarDarPermiso() { alDarPermiso?() }
    @objc private func tocarInicio() { alCambiarInicio?(inicio.state == .on) }
    @objc private func tocarSalir() { alSalir?() }
    @objc private func tocarActivarDesbloqueo() { alActivarDesbloqueo?() }
    @objc private func tocarAgregarIphone() { alAgregarIphone?() }
    @objc private func tocarDejarDeEsperar() { alDejarDeEsperar?() }
    @objc private func tocarTurn OffDesbloqueo() { alTurn OffDesbloqueo?() }
    @objc private func tocarClose() { ventana.close() }
}
