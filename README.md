# Club de las 100

App para iPhone para hacer push-ups todos los días entre dos personas. El que crea el equipo elige el club, y cada día es un partido de Liga o de Copa Libertadores: cada uno que completa su objetivo mete un gol.

## App web (la que usamos ahora)

Se usa desde **https://demianberjman.github.io/Push-ups/**. En el iPhone: abrila en Safari, tocá Compartir → **Agregar a inicio** y usala desde el ícono.

- No hay registro: cada teléfono entra con una cuenta anónima de Supabase. El que crea el equipo recibe un código de 6 letras y el otro se une con ese código.
- Los datos están en Supabase (`supabase/schema.sql`): cada uno ve solo su equipo y escribe solo lo suyo.
- El código está en `web/`. El motor del juego (`web/js/engine.js`) es el mismo que el de la versión de iPhone y tiene tests: `node --test web/test/engine.test.mjs`.
- Cada cambio en `web/` se prueba y se publica solo con GitHub Actions (`.github/workflows/web.yml`).

La versión nativa para iPhone (abajo) queda lista para cuando haya cuenta de Apple Developer.

## Cómo funciona

- **El partido del día:** si completan los dos, ganan 2–0. Si completa uno, empatan 1–1. Si no completa ninguno, pierden 0–2.
- **Penales:** en eliminación directa, un empate se define por penales. Los ganan si entre los dos llegaron al 75% de la suma de los objetivos.
- **Calendario:** martes y jueves se juega la Libertadores. El resto de los días, la Liga.
  - La Liga son 16 fechas y playoffs entre los 8 primeros. El clásico va en la fecha 15.
  - La Copa son 6 fechas de grupo, octavos, cuartos y semis de ida y vuelta, y una final única un sábado. Dura unas 6 semanas.
  - La próxima edición de la Copa arranca 4 semanas después de que termina la de ustedes.
- **Simulación:** los partidos entre los otros equipos se simulan con una semilla fija, así dan igual en los dos iPhone. Cuando un día queda cerrado, el primero que lo cierra guarda el "acta" en iCloud y el otro la usa tal cual.
- **Cierre del día:** el partido cierra a medianoche. Lo de ayer se puede cargar o corregir hasta las 10:00.
- **Comodín:** hay uno por mes para los dos, para enfermedad o viaje. Ese día no se juega y no cuenta como derrota.
- **Objetivo:** cada uno elige el suyo, de 10 a 100. Un cambio arranca al día siguiente.

## Estructura

| Carpeta | Qué tiene |
|---|---|
| `ClubDeLas100/Engine` | El juego: equipos, simulación, Liga y Copa. Es Swift puro y tiene tests. |
| `ClubDeLas100/Model` | Estado de la app y datos guardados en el iPhone. |
| `ClubDeLas100/Sync` | Sincronización por iCloud (CloudKit) y recordatorios. |
| `ClubDeLas100/Views` | Pantallas en SwiftUI: armado inicial, Hoy, Liga, Copa, Progreso y Ajustes. |
| `ClubDeLas100Tests` | Tests del motor del juego. |

## Ponerla en tu iPhone

Necesitás una Mac con Xcode 16 o más nuevo y tu cuenta de Apple Developer.

1. Instalá XcodeGen: `brew install xcodegen`.
2. En `project.yml` cambiá:
   - `com.example.clubdelas100` por tu identificador, por ejemplo `com.tuapellido.clubdelas100`. Aparece en tres lugares: la app, los tests y el contenedor de iCloud (`iCloud.` + tu identificador).
   - `DEVELOPMENT_TEAM` por tu Team ID. Está en developer.apple.com, en Membership.
3. En la carpeta del proyecto corré `xcodegen` y abrí `ClubDeLas100.xcodeproj`.
4. En Xcode, en el target, abrí **Signing & Capabilities** y revisá que el contenedor de iCloud aparezca tildado. Si no existe, tocá **+** y crealo con el mismo nombre.
5. Conectá tu iPhone y tocá **Run** (⌘R). Para correr los tests, ⌘U.

## Probarla entre los dos (TestFlight)

1. **Generá las tablas de iCloud.** Usá la app una vez en modo desarrollo: creá el equipo, cargá push-ups, aceptá la invitación desde otro iPhone y usá el comodín. Así se crean todos los tipos de registro.
2. **Pasalas a producción.** Entrá a [CloudKit Console](https://icloud.developer.apple.com), elegí el contenedor y tocá **Deploy Schema Changes**. Sin este paso, la versión de TestFlight no puede guardar nada.
3. **Subí la app.** En Xcode: **Product → Archive → Distribute App → App Store Connect**.
4. **Invitá a Lucas.** En App Store Connect, en TestFlight, creá un grupo de testers externos y sumalo con su email. La primera vez Apple revisa la beta, que suele tardar menos de un día.
5. **Armen el equipo.** Lucas instala TestFlight y la app. Vos creás el equipo y le mandás la invitación por WhatsApp. Él la abre desde su iPhone con la app ya instalada.

Lucas necesita su propia cuenta de Apple con iCloud activado.

## Pendiente

- Widget para la pantalla de inicio.
- Contar con la voz.
- Revisar la lista de equipos de Primera de cada temporada (`Engine/Teams.swift`).
