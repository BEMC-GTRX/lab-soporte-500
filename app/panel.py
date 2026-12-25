"""Panel de temperaturas de la sala de servidores (laboratorio lab-soporte-500).

Muestra en http://localhost:8083/ la última lectura de los racks. Cada vez que alguien
abre el panel, la consulta se anota en un historial: en una sala de servidores interesa
saber qué temperatura se vio y a qué hora. Si la consulta no se puede anotar, el panel
responde 500 Internal Server Error y escribe el motivo en el diario del servicio.
Las temperaturas son simuladas. Solo usa la biblioteca estándar de Python.
"""

from datetime import datetime
from html import escape
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import sys
import threading
import time

DIRECCION = "127.0.0.1"
PUERTO = 8083
LECTURA = "/run/labsala/ultima.json"
HISTORIAL = "/srv/labsala/panel/historial.csv"
MAXIMO_CONSULTAS = 200      # el historial guarda solo las últimas consultas
SEGUNDOS_RECIENTE = 30      # una lectura más vieja que esto ya no sirve para vigilar
AVISO_GRADOS = 27.0         # umbral de aviso de este laboratorio

ESTILO = """
    body { font-family: sans-serif; max-width: 720px; margin: 40px auto; padding: 0 16px;
           background: #f5f6f8; color: #222; line-height: 1.5; }
    h1 { color: #0b6e4f; } h1.error { color: #b3261e; }
    table { border-collapse: collapse; width: 100%; background: #fff; }
    th, td { border: 1px solid #d5d8dd; padding: 8px 12px; text-align: left; }
    .nota { color: #5a5f66; font-size: 0.9em; }
"""

cerrojo = threading.Lock()


def pagina(titulo, cuerpo):
    return f"""<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{titulo}</title>
  <style>{ESTILO}</style>
</head>
<body>
{cuerpo}
</body>
</html>
""".encode("utf-8")


def leer_ultima():
    """Devuelve la última lectura del recolector, o None si no hay ninguna reciente."""
    try:
        with open(LECTURA, encoding="utf-8") as archivo:
            lectura = json.load(archivo)
        if time.time() - lectura["momento"] > SEGUNDOS_RECIENTE:
            return None
        return lectura
    except (OSError, ValueError, KeyError):
        return None


def guardar_consulta(lectura):
    """Anota la consulta en el historial.

    Escribe una copia nueva y la cambia por la anterior solo cuando está completa: así un
    fallo a medias nunca estropea el historial que ya existía.
    """
    racks = lectura["racks"] if lectura else {}
    maxima = max(racks.values()) if racks else ""
    linea = f"{datetime.now():%Y-%m-%d %H:%M:%S},{maxima}\n"
    nuevo = HISTORIAL + ".nuevo"
    with cerrojo:
        try:
            with open(HISTORIAL, encoding="utf-8") as archivo:
                lineas = archivo.readlines()
        except FileNotFoundError:
            lineas = []
        lineas = (lineas + [linea])[-MAXIMO_CONSULTAS:]
        try:
            with open(nuevo, "w", encoding="utf-8") as archivo:
                archivo.writelines(lineas)
                archivo.flush()
                os.fsync(archivo.fileno())
            os.replace(nuevo, HISTORIAL)
        except OSError as error:
            try:
                os.unlink(nuevo)
            except OSError:
                pass
            raise OSError(error.errno, error.strerror, HISTORIAL) from error


def pagina_panel(lectura):
    if lectura is None:
        tabla = "<p><strong>Sin lecturas recientes:</strong> el recolector no envía datos.</p>"
    else:
        filas = "".join(
            f"<tr><td>{escape(rack)}</td><td>{grados:.1f} °C</td>"
            f"<td>{'AVISO' if grados > AVISO_GRADOS else 'Normal'}</td></tr>"
            for rack, grados in sorted(lectura["racks"].items())
        )
        hora = datetime.fromtimestamp(lectura["momento"])
        tabla = (
            "<table><tr><th>Rack</th><th>Temperatura</th><th>Estado</th></tr>"
            f"{filas}</table><p class=\"nota\">Lectura de las {hora:%H:%M:%S}. "
            f"Aviso a partir de {AVISO_GRADOS:.0f} °C. Datos simulados.</p>"
        )
    return pagina(
        "Sala de servidores",
        f"  <h1>Sala de servidores: temperaturas</h1>\n  {tabla}",
    )


PAGINA_ERROR = pagina(
    "Error interno",
    '  <h1 class="error">500 Internal Server Error</h1>\n'
    "  <p>El panel no pudo completar la petición. Avisa a soporte técnico.</p>",
)


class Manejador(BaseHTTPRequestHandler):
    def version_string(self):       # cabecera Server
        return "panel-sala"

    def _responder(self, con_cuerpo):
        if self.path.split("?", 1)[0] != "/":
            self.send_error(404)
            return
        lectura = leer_ultima()
        try:
            guardar_consulta(lectura)
            codigo, cuerpo = 200, pagina_panel(lectura)
        except OSError as error:
            # Al usuario se le da un mensaje general; el detalle queda para soporte.
            print(f"ERROR no se pudo guardar la consulta: {error}", flush=True)
            codigo, cuerpo = 500, PAGINA_ERROR
        self.send_response(codigo)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(cuerpo)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if con_cuerpo:
            self.wfile.write(cuerpo)

    def do_GET(self):
        self._responder(True)

    def do_HEAD(self):
        self._responder(False)

    # Cada petición queda en el diario del servicio (journalctl -u labsala-panel).
    def log_message(self, formato, *args):
        print(f"{self.address_string()} {formato % args}", flush=True)


def main():
    servidor = ThreadingHTTPServer((DIRECCION, PUERTO), Manejador)
    print(f"Panel escuchando en {DIRECCION}:{PUERTO}", flush=True)
    try:
        servidor.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        servidor.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
