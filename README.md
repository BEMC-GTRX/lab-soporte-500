# Laboratorio de soporte: el panel de la sala de servidores da error 500

Reto práctico de **soporte técnico**. En una sala de servidores hay un panel que muestra
la temperatura de cada rack. Un día deja de funcionar y responde
`500 Internal Server Error`. Alguien ya ha intentado arreglarlo y sigue igual. Tu
trabajo es averiguar qué pasa, dejarlo funcionando y conseguir que no se repita.

Es un caso típico de centro de datos y se resuelve entero desde la terminal. La sala y
las temperaturas son simuladas; la avería es de verdad.

> **Si quieres resolverlo por tu cuenta**, no abras `romper.sh`: ahí se ve
> cómo se fabrica la avería. Las pistas están en [PISTAS.md](PISTAS.md) y se abren de
> una en una.

Vídeos: [YouTube](https://www.youtube.com/@localtechlab-d7e) ·
[Instagram](https://www.instagram.com/localtechlab502) ·
[Facebook](https://www.facebook.com/LocalTechLab502)

## Qué vas a aprender

- Reproducir el error que reporta un usuario con `curl`.
- Pasar de una dirección web al programa y al servicio que la atienden.
- Encontrar el motivo real de un error 500, que la página nunca muestra.
- Qué hacer cuando dos comandos fiables parecen contradecirse.
- La diferencia entre quitar el síntoma y corregir la causa.

## Requisitos

- **Parrot OS, Debian** o una distribución derivada, con systemd. Lo ideal es una
  máquina virtual.
- Un usuario con permisos de `sudo`.
- El puerto **8083** libre y 500 MB libres en el disco.
- `git` para descargarlo (`sudo apt install git` si no lo tienes).
- Conexión a internet para descargar el laboratorio y los paquetes que te falten.

## Instalación

```bash
git clone https://github.com/BEMC-GTRX/lab-soporte-500.git
cd lab-soporte-500
./instalar.sh
```

El script pide tu contraseña de `sudo`. Al terminar debe mostrar:

```
[OK] Laboratorio listo en http://localhost:8083/ (responde 200 OK).
Para provocar la avería: sudo ./romper.sh
```

Abre <http://localhost:8083/> en el navegador: verás la temperatura de los cuatro racks.

## El reto

### 1. Comprueba que todo funciona

```bash
./verificar.sh
```

```
[OK] http://localhost:8083/ responde 200: el panel funciona.
[OK] El servidor está estable: no queda nada pendiente.
```

### 2. Provoca la avería

```bash
sudo ./romper.sh
```

Tarda unos segundos y termina con el aviso que recibe soporte:

```
Un operador de la sala de servidores llama a soporte:

  «El panel de temperaturas, http://localhost:8083/, me da un error y no puedo
  vigilar los racks. El turno de noche ya hizo limpieza en ese servidor, pero
  sigue igual».
```

### 3. Encuéntrala y repárala

Ponte en el lugar de un técnico que llega a un servidor que no conoce. Solo tienes la
dirección del panel y lo que cuenta el operador. Tres reglas ayudan mucho:

1. **Mira antes de tocar.** Primero entiende qué pasa; después cambia algo.
2. **Cada dato sale del anterior.** No adivines nombres: que te los dé un comando.
3. **Si dos comandos no cuadran, ahí está la avería.** No descartes ninguno: pregúntate
   qué mide cada uno.

Comprueba tu avance cuando quieras con `./verificar.sh`:

| Resultado | Qué significa |
|---|---|
| `[AVERÍA]` | El panel sigue sin funcionar. |
| `[PENDIENTE]` | El panel funciona, pero queda trabajo: la avería volverá o hay un servicio parado. |
| Dos líneas `[OK]` | Reto superado: funciona y no va a volver. |

Está resuelto cuando `./verificar.sh` da dos `[OK]` **sin volver a ejecutar
`instalar.sh`**, que lo deja todo como nuevo.

### 4. Si te atascas

[PISTAS.md](PISTAS.md) tiene seis pistas, de la más ligera a la más clara. Abre solo la
que necesites.

### 5. Repite

`sudo ./romper.sh` vuelve a provocar la avería cada vez que el panel funciona. Para
empezar de cero, `./instalar.sh`.

## 500 no es lo mismo que 502

| Código | Quién falla | Por dónde se empieza |
|---|---|---|
| `500 Internal Server Error` | La aplicación **contesta**, pero no puede completar la petición. | Por la propia aplicación: está viva y suele dejar escrito el motivo. |
| `502 Bad Gateway` | Un intermediario (proxy) no obtuvo una respuesta válida de la aplicación. | Por la aplicación que hay detrás del proxy: ¿está en marcha? |

Para practicar el 502 hay otro laboratorio:
[soporte-502](https://github.com/BEMC-GTRX/lab-nginx-codigos/tree/main/soporte-502).

## Seguridad

- El panel solo escucha en `127.0.0.1:8083`: no es accesible desde la red.
- Los servicios se ejecutan con un usuario sin privilegios y solo pueden escribir en las
  carpetas del laboratorio.
- La avería no puede afectar a tus archivos ni a tus programas: ocurre entera dentro del
  laboratorio.
- Los scripts se detienen sin cambiar nada si el puerto está ocupado o si encuentran
  archivos, carpetas o usuarios con el mismo nombre que no son del laboratorio.
- Nada arranca solo al encender el equipo.

<details>
<summary><strong>Qué cambia exactamente en tu sistema</strong> (puede darte pistas del reto)</summary>

- Instala, solo si faltan, los paquetes `curl`, `iproute2`, `procps`, `lsof`,
  `e2fsprogs` y `python3`.
- Crea el usuario de sistema `labsala`, sin contraseña y sin acceso.
- Copia dos programas en `/opt/labsala/` y su configuración en `/etc/labsala/`.
- Añade tres unidades en `/etc/systemd/system/`: `labsala-panel.service`,
  `labsala-recolector.service` y `srv-labsala.mount`.
- Crea un **disco simulado**: el archivo `/var/lib/labsala/disco.img`, que ocupa siempre
  100 MB, montado en `/srv/labsala`. Los servicios guardan ahí sus datos, así que el
  disco real de tu equipo no se puede llenar.

</details>

## Solución de problemas

**«El puerto 8083 ya está en uso por otro programa»**
El mensaje muestra cuál es. Ciérralo y vuelve a ejecutar `./instalar.sh`.

**Después de reiniciar el equipo, el panel no responde**
Es normal: el laboratorio no arranca solo. Ejecuta `./instalar.sh`.

**«No se puede desmontar /srv/labsala»**
Tienes una terminal u otro programa dentro de esa carpeta. Sal con `cd ~`, cierra lo que
la use y vuelve a intentarlo.

**«Ejecuta este script con sudo»**
`romper.sh` necesita permisos de administrador: `sudo ./romper.sh`.

## Desinstalación

```bash
./desinstalar.sh
```

Retira los servicios, los programas, la configuración, los datos y el usuario del
laboratorio. Se quedan los paquetes que se instalaron, porque otros programas pueden
usarlos, y las líneas que los servicios dejaron en el diario del sistema (`journalctl`),
que Linux borra con el tiempo. Después puedes borrar la carpeta que descargaste.

## Archivos

| Archivo | Función | ¿Desvela la avería? |
|---|---|---|
| `instalar.sh` | Instala el laboratorio o lo deja como nuevo. | Algo |
| `romper.sh` | Provoca la avería. | **Sí** |
| `verificar.sh` | Dice si está averiado, a medias o resuelto. No necesita `sudo`. | Algo |
| `desinstalar.sh` | Retira todo lo que instaló el laboratorio. | Algo |
| `comun.sh` | Datos y comprobaciones que comparten los scripts. | Algo |
| `PISTAS.md` | Seis pistas que se abren de una en una. | Poco a poco |
| `app/`, `sistema/` | Los programas, su configuración y sus servicios. | Algo |

## Aviso

Úsalo solo en tu propio equipo o en un laboratorio autorizado.
