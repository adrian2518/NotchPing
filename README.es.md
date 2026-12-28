# NotchPing

Las notificaciones de tu Mac, en el notch. NotchPing convierte el notch del MacBook en una pequeña
"Dynamic Island" para las notificaciones de macOS: aparecen desde el notch, quedan en una lista que se abre
pasando el mouse y mantienen sus botones nativos, incluida la **respuesta rápida** de apps como WhatsApp y Telegram.

> English: [README.md](README.md)

<p align="center"><img src="docs/images/peek.png" alt="Un aviso aparece desde el notch" width="720"></p>

| | |
|---|---|
| ![Pasá el mouse para ver la lista, con los botones nativos de cada aviso](docs/images/list.png) | ![Respondé sin dejar lo que estás haciendo](docs/images/reply.png) |
| Pasá el mouse para ver la lista, con los botones nativos de cada aviso | Respondé sin dejar lo que estás haciendo |
| ![En reposo: cantidad sin leer y las apps de donde vienen](docs/images/idle.png) | ![Configuración](docs/images/settings.png) |
| En reposo: cantidad sin leer y las apps de donde vienen | Configuración |

- **Al instante**: lee el banner nativo apenas macOS lo muestra (~0,3 s) y lo oculta, así lo ves una sola vez.
- **Botones nativos y respuesta rápida**: Responder, Marcar como leído, Posponer… desde el notch.
- **Modos**: Normal, Sin popup, Privado (texto oculto hasta tocarlo) y Pausado, más un modo aparte para llamadas.
- **Detecta llamadas**: si una app usa el micrófono o la cámara, aplica el modo de llamada.
- **Reglas por app**: silenciar una app siempre, o solo durante llamadas.
- **Liviana**: ~0,5–1 % de un núcleo en reposo, ~50 MB de memoria.
- **Programable**: mandá tus propios avisos desde scripts con el CLI `notch` o una API HTTP local.

Requiere macOS 14 o posterior. Funciona en cualquier Mac; en pantallas sin notch dibuja uno cuando hay algo que mostrar.

## Instalación

1. Bajá **NotchPing-x.y.z.dmg** desde [Releases](../../releases/latest), abrilo y arrastrá NotchPing a Aplicaciones.
2. Abrí NotchPing. No está notarizada por Apple (eso requiere una cuenta paga de desarrollador), así que macOS
   bloquea el primer arranque: andá a **Ajustes del Sistema → Privacidad y seguridad**, bajá y tocá **Abrir igual**.
3. Dale los permisos de abajo.

Las versiones se firman con el mismo certificado, así que al actualizar no se pierden los permisos.

### Compilar desde el código

Con Xcode o las Command Line Tools (Swift 6):

```sh
git clone https://github.com/adrian2518/NotchPing.git && cd NotchPing
./scripts/bundle.sh            # arma build/NotchPing.app y build/notch
open build/NotchPing.app
```

En [CONTRIBUTING.md](CONTRIBUTING.md#signing) se explica cómo firmarla con una identidad estable, para que
macOS no pierda los permisos cada vez que recompilás.

## Permisos

| Permiso | Para qué | Sin él |
|---|---|---|
| **Accesibilidad** | Leer los banners al instante, ocultar el nativo, usar sus botones y responder | Los avisos llegan ~5 s tarde, se ve también el banner nativo, sin botones |
| **Acceso total al disco** | Leer la base de Notification Center: app de origen, íconos y avisos que llegan sin banner | Solo se ven los banners |

Los dos están en **Ajustes del Sistema → Privacidad y seguridad** (en macOS 27.3 Accesibilidad está en
“System & App Protection Override”). Configuración → Permisos muestra qué falta.

**Qué hace NotchPing con tus datos**: todo queda en tu Mac, nunca manda nada por la red.
Los detalles, incluido el historial opcional en disco, están en [SECURITY.md](SECURITY.md).

## Uso

- **Pasá el mouse** por el notch para abrir la lista. Tocá un aviso para abrir su app; en WhatsApp,
  Telegram, Mensajes y Signal eso borra todos los avisos del mismo chat, y responder también.
- **Configuración**: desde el ícono de la barra de menús, o abriendo NotchPing de nuevo desde Aplicaciones o
  Spotlight (útil si ocultaste el ícono).
- **Respuesta rápida**: si el aviso tiene Responder, escribí en el notch y apretá Enter. Los botones duran
  unos 20 s después de que llega el aviso, o mientras mirás el notch o escribís.
- Las llamadas, pedidos de permiso y códigos de verificación mantienen su banner nativo.

## Mandar tus propios avisos

```sh
cp build/notch /usr/local/bin/
notch -a Terminal -i hammer.fill "Build terminado" "0 errores"
notch --status        # diagnóstico (JSON)
```

Por HTTP, el servidor escucha solo en `127.0.0.1` y pide el token que NotchPing crea al abrirse:

```sh
TOKEN=$(cat ~/Library/Application\ Support/NotchPing/token)
curl -s -X POST http://127.0.0.1:7878/notify \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"title":"Hola","body":"desde curl","app":"Mail"}'
```

## Cómo funciona

Ver [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). NotchPing depende de cómo funciona Notification Center por
dentro, algo que Apple no documenta y puede cambiar en cualquier versión de macOS. Probado en macOS 27.3.

## Licencia

[MIT](LICENSE)
