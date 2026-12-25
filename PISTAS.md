# Pistas

Abre solo la que necesites y vuelve a intentarlo antes de abrir la siguiente. Cada una
da por hecho que ya tienes lo de la anterior.

<details>
<summary><strong>Pista 1.</strong> No sé por dónde empezar</summary>

El panel contesta, aunque sea con un error: hay un programa vivo detrás. Averigua cuál.
`sudo ss -ltnp` dice qué proceso atiende cada puerto, y `systemctl status <PID>`, a qué
servicio pertenece ese proceso.

</details>

<details>
<summary><strong>Pista 2.</strong> Ya sé qué servicio es, pero no por qué falla</summary>

La página de un error 500 nunca cuenta el motivo. El servicio sí: lo deja en su diario.

```bash
sudo journalctl -u <servicio> -n 5 --no-pager
```

Lee el mensaje entero. Dice qué intentaba hacer, en qué archivo y por qué no pudo.

</details>

<details>
<summary><strong>Pista 3.</strong> Ya tengo el mensaje de error</summary>

Comprueba lo que dice, sin fiarte. Hay dos formas de medirlo: `df -h <carpeta>` pregunta
al sistema de archivos cuánto tiene ocupado, y `sudo du -sh <carpeta>` suma los archivos
que se ven en ella. Usa las dos y compara.

</details>

<details>
<summary><strong>Pista 4.</strong> Los números no cuadran</summary>

Ninguno de los dos miente: miden cosas distintas. En Linux, borrar un archivo le quita el
nombre, pero su contenido solo se libera cuando ningún programa lo tiene abierto.
Recuerda qué dijo el operador que había hecho el turno de noche.

`lsof` enseña los archivos abiertos. Busca en su manual (`man lsof`) la opción `+L1`.

</details>

<details>
<summary><strong>Pista 5.</strong> Ya sé quién ocupa el espacio y cómo recuperarlo</summary>

¿Y mañana? Si `./verificar.sh` dice `[PENDIENTE]`, has quitado el síntoma. Pregúntate por
qué ese archivo llegó a ser tan grande. Antes de liberar el espacio aún se puede leer lo
que contiene, a través de `/proc/<PID>/fd/<número>`. Los dos datos están en la salida de
`lsof`.

</details>

<details>
<summary><strong>Pista 6.</strong> Ya sé qué escribe, pero no cómo pararlo</summary>

`systemctl cat <servicio>` muestra cómo arranca un servicio y de dónde lee su
configuración. Lee ese archivo y sus comentarios. Un servicio que lee su configuración al
arrancar no se entera de un cambio hasta que se reinicia.

</details>
