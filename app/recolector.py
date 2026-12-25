"""Recolector de temperaturas de la sala (laboratorio lab-soporte-500).

Lee los sensores de cada rack (simulados), deja la última lectura en
/run/labsala/ultima.json para el panel y anota su actividad en
/srv/labsala/recolector/recolector.log. La configuración está en
/etc/labsala/recolector.conf. Solo usa la biblioteca estándar de Python.
"""

from datetime import datetime
import json
import os
import random
import signal
import sys
import time

LECTURA = "/run/labsala/ultima.json"
REGISTRO = "/srv/labsala/recolector/recolector.log"
RACKS = ("R01", "R02", "R03", "R04")
SENSORES = 8                # sensores por rack
SEGUNDOS_LECTURA = 5        # cada cuánto se publica una lectura
SEGUNDOS_RESUMEN = 60       # cada cuánto se anota una línea de resumen
SEGUNDOS_MUESTRA = 0.02     # en modo debug, cada cuánto se anotan los 32 sensores


class Registro:
    """Archivo de registro que se abre una vez, al arrancar, y se mantiene abierto."""

    def __init__(self, ruta):
        self.descriptor = os.open(ruta, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o644)
        self.fallando = False

    def escribir(self, texto):
        try:
            os.write(self.descriptor, texto.encode("utf-8"))
            self.fallando = False
        except OSError as error:
            if not self.fallando:   # se avisa una vez, no en cada intento
                print(f"AVISO no se puede escribir en el registro: {error}", flush=True)
            self.fallando = True


def ahora():
    return f"{datetime.now():%Y-%m-%d %H:%M:%S.%f}"[:-3]


def publicar(temperaturas):
    nuevo = LECTURA + ".nuevo"
    with open(nuevo, "w", encoding="utf-8") as archivo:
        json.dump({"momento": time.time(), "racks": temperaturas}, archivo)
    os.replace(nuevo, LECTURA)


def main():
    nivel = os.environ.get("NIVEL_LOG", "info").strip().lower()
    if nivel not in ("info", "debug"):
        print(f"ERROR NIVEL_LOG={nivel!r} no es válido: usa info o debug", flush=True)
        return 1
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))

    registro = Registro(REGISTRO)
    print(f"Recolector en marcha, registro en {REGISTRO}", flush=True)
    registro.escribir(f"{ahora()} INFO recolector en marcha, nivel={nivel}\n")

    temperaturas = {rack: round(random.uniform(21.0, 24.0), 1) for rack in RACKS}
    proxima_lectura = proximo_resumen = 0.0
    while True:
        reloj = time.monotonic()
        if reloj >= proxima_lectura:
            for rack in RACKS:
                cambio = random.uniform(-0.2, 0.2)
                temperaturas[rack] = round(min(26.0, max(20.0, temperaturas[rack] + cambio)), 1)
            publicar(temperaturas)
            proxima_lectura = reloj + SEGUNDOS_LECTURA
        if reloj >= proximo_resumen:
            resumen = " ".join(f"{rack}={grados}" for rack, grados in temperaturas.items())
            registro.escribir(f"{ahora()} INFO lectura correcta {resumen}\n")
            proximo_resumen = reloj + SEGUNDOS_RESUMEN
        if nivel == "debug":
            registro.escribir("".join(
                f"{ahora()} DEBUG rack={rack} sensor={sensor:02d} "
                f"muestra={temperaturas[rack] + random.uniform(-0.05, 0.05):.3f} intento=1 crc=ok\n"
                for rack in RACKS for sensor in range(1, SENSORES + 1)
            ))
            time.sleep(SEGUNDOS_MUESTRA)
        else:
            time.sleep(1)


if __name__ == "__main__":
    sys.exit(main())
