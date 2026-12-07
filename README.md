# Rubípticos

Juego de crípticos en español hecho con Ruby on Rails 8 para el Taller de Tecnologías de Producción de Software (opción Ruby).

El jugador elige una dificultad, recibe un críptico al azar que todavía no jugó y tiene
5 intentos para resolverlo. Puede pedir pistas (restan puntos) o rendirse. Hay tabla de
posiciones semanal, histórica y por rachas, y un panel de backend para administrar el catálogo,
la sincronización, los puntajes, los jugadores y los usuarios.

## Requisitos

- Ruby 3.3 o superior. El archivo `.ruby-version` fija la versión que usa el equipo
  (rbenv, asdf o mise la toman de ahí).
- Bundler (`gem install bundler`).
- SQLite 3 (la gema `sqlite3` trae el motor precompilado, no hace falta instalarlo aparte).
- Git.
- Conexión a internet la primera vez: `db:seed` descarga el catálogo de la cátedra.
- (opcional) Node.js 18 o superior, solo para tests de JavaScript.

No hace falta Node para levantar la app: los assets usan importmap y Propshaft.

## Cómo levantarla

### Linux y macOS

```bash
git clone https://github.com/zecee/rubipticos.git
cd rubipticos
bundle install
bin/rails db:setup    # crea la base, carga el esquema y corre db/seeds.rb
bin/dev               # levanta el servidor en http://localhost:3000
```

`bin/setup` hace lo mismo en un paso (instala gemas, prepara la base y levanta el servidor).

### Windows

La forma recomendada es WSL 2 (Ubuntu), que es como lo recomienda la guía oficial de Rails:

1. En PowerShell como administrador: `wsl --install`, y reiniciar.
2. Dentro de Ubuntu, instalar las dependencias de compilación
   (`sudo apt install build-essential libyaml-dev libssl-dev zlib1g-dev git`) y Ruby con
   rbenv, asdf o mise.
3. Seguir los mismos pasos de Linux. El servidor queda accesible desde el navegador de
   Windows en http://localhost:3000.

Para Windows nativo hay que instalar Ruby con [RubyInstaller](https://rubyinstaller.org/)
(versión *with Devkit*) y agregar la plataforma al lockfile antes de instalar las gemas:

```powershell
bundle lock --add-platform x64-mingw-ucrt
bundle install
ruby bin/rails db:setup
ruby bin/rails server
```

## Datos de prueba (db/seeds.rb)

`bin/rails db:setup` (o `bin/rails db:seed` sobre una base existente) deja el sistema listo
para jugar. El seed es idempotente: se puede correr varias veces sin duplicar datos.

En todos los entornos carga:

- **Admin de prueba**: `admin@rubipticos.test` / `password`. Para usar otra contraseña,
  definir la variable de entorno `ADMIN_PASSWORD` antes de correr el seed por primera vez.
- **Reglas de puntaje iniciales**: 100 puntos para cada tipo y multiplicadores 1, 2 y 3
  para fácil, medio y avanzado.
- **Catálogo de la cátedra**, con el mismo sincronizador que usa el botón «Sincronizar ahora»
  (`https://ecorrons.github.io/cryptics-api/v1/cryptics.json`). Si no hay conexión, el seed
  avisa y sigue. Después se puede sincronizar desde el backend o volver a correr `db:seed`.

Solo en desarrollo agrega, además:

- **Jugadores de demo** con historial en las tres dificultades. Las fechas son relativas al
  momento en que se corre el seed, así que siempre quedan recientes.
- **Partidas de ejemplo** (jugadores «Demo 01» a «Demo 14») para ver las estadísticas de
  cada críptico en el backend: 100 % resuelto, 60 %, nunca resuelto, más de una hora y
  asignado sin jugar.
- **Crípticos de ejemplo** (`demo-001` y `demo-002`, origen «Demo local»), uno de ellos
  inactivo. Como no vienen en la fuente, la siguiente sincronización los desactiva.

Los jugadores de demo no se pueden usar para jugar, porque la identidad de un jugador es un
token aleatorio que solo tiene su navegador. Para jugar, elegí un nombre nuevo en la portada.

Para empezar de cero con los datos de demo frescos:

```bash
bin/rails db:reset
```

## Guía rápida para demo

1. `bin/rails db:reset` y `bin/dev`.
2. **Juego**: entrar a http://localhost:3000, elegir un nombre y jugar un críptico de cada
   dificultad. Probar un intento incorrecto, pedir pistas, resolver y rendirse.
3. **Tabla de posiciones** (`/leaderboard`): ver las pestañas semanal, histórica y de rachas,
   y el filtro por dificultad. La semana arranca el lunes, así que un lunes la tabla semanal
   solo muestra lo jugado ese día.
4. **Backend** (`/admin`): ingresar con el admin de prueba y recorrer Crípticos
   (filtros y estadísticas), Sincronización (correr «Sincronizar ahora» y ver el informe),
   Puntajes, Jugadores (bloquear un nombre y reiniciar la tabla), Configuración y Usuarios.
5. **Permisos**: desde Usuarios, crear un editor de puntajes, ingresar con él y comprobar
   que solo ve Puntajes y el cambio de su contraseña. Si escribe a mano otra URL del
   backend, recibe un 403.
6. **Catálogo con errores**: en Configuración, cambiar la URL de la fuente por
   `https://ecorrons.github.io/cryptics-api/v1/cryptics_with_errors.json` y sincronizar. El
   informe lista los crípticos rechazados con su motivo. Después, volver a la URL original.

## Tests y calidad

```bash
bin/rails test                       # modelos, servicios, controladores e integración
node --test test/javascript/*.mjs    # controladores Stimulus (requiere Node.js)
bin/rubocop                          # estilo
bin/ci                               # estilo, auditorías de seguridad, tests y seeds
```

## Decisiones de diseño

**Catálogo y sincronización**

- Los crípticos se guardan en la base y el juego siempre los lee de ahí. La fuente solo se
  consulta al sincronizar (`Cryptics::Sync`), por HTTP con un timeout de 10 s.
- Cada sincronización queda registrada en `SyncRun` con fecha, admin, versión, cantidades y
  rechazos. Si la versión coincide con la última sincronización exitosa, se informa
  «Sin cambios».
- Un críptico inválido se saltea y se informa, y los demás se procesan igual. Un críptico
  que ya no viene en la fuente se desactiva y no se borra, porque puede tener partidas.
  `deactivated_by_sync` distingue si lo desactivó la sincronización o un admin.
- La URL de la fuente y el texto de bienvenida viven en `AppSetting`, una tabla de una sola
  fila (asegurada por un check constraint).

**Jugadores**

- No hay un registro como tal: el jugador elige un nombre y recibe un token aleatorio en una cookie
  firmada y `httponly` que dura un año. En la base solo se guarda el SHA-256 del token.
- El nombre es único sin distinguir mayúsculas (`name_key` con índice único). Si está
  tomado, se sugiere una variante (`Pepito_2`).
- Un jugador bloqueado deja de aparecer en la tabla de posiciones, y es informado de su situación del lado del frontend.

**Partidas**

- Cada partida es una máquina de estados: `PREPARED` → `IN_PROGRESS` → `SOLVED`,
  `SURRENDERED` o `FAILED`. El cronómetro arranca recién al presionar Jugar.
- Las reglas también se aseguran en la base: un críptico se juega una sola vez por jugador
  (índice único) y un jugador tiene como máximo una partida pendiente (índice único parcial).
  Intentos y pistas tienen check constraints.
- Las transiciones usan `with_lock` para que dos pedidos simultáneos no rompan el estado.
- La respuesta se valida en el servidor y nunca viaja al navegador antes de resolver. Se
  compara normalizada: sin tildes, mayúsculas, espacios ni signos, pero distinguiendo la Ñ.
- El tiempo oficial se calcula en el servidor con `started_at` y `finished_at`.

**Puntaje, rachas y tabla de posiciones**

- `Scoring::Calculate` aplica la fórmula: base × tiempo × pistas × racha,
  con un mínimo de 10 puntos. Los puntos de cada tipo y los multiplicadores por dificultad
  se editan desde el backend.
- Cada partida guarda sus puntos al resolverse, así que un cambio en las reglas no
  recalcula partidas viejas.
- La racha se calcula a partir de los días con al menos un críptico resuelto, en la zona
  horaria de Buenos Aires. No se guarda aparte, así que nunca queda desincronizada.
- Reiniciar la tabla de posiciones no borra partidas: guarda la fecha del reinicio y la
  tabla solo cuenta lo resuelto desde entonces.

**Backend y permisos**

- El login usa el generador de autenticación de Rails 8. El primer admin se crea en
  `db/seeds.rb` y no hay registro público.
- Hay dos roles: `admin` y `score_editor`. `Admin::BaseController` exige rol admin por
  defecto, y solo los controladores que lo declaran con `allow_score_editors` abren el acceso
  al editor. Así, una sección nueva nace cerrada. Los permisos se controlan en el servidor,
  no solo ocultando links.

**Organización del código**

- Los controladores solo manejan la petición y la respuesta. Las reglas de cada entidad
  están en los modelos, y los casos de uso que coordinan varios modelos están en
  `app/services`. Las convenciones del equipo están en `AGENTS.md`.
- La interactividad usa Hotwire (Turbo y Stimulus), sin frameworks de frontend aparte.
- El código está en inglés y la interfaz en español. La interfaz es responsive.
