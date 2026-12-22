# Faux débogueur : accepte la connexion de Godot (--remote-debug) et jette ce qu'il envoie,
# pour que le moteur active ses profileurs (ServersDebugger n'existe qu'avec un débogueur).
import socket, sys
port = int(sys.argv[1]) if len(sys.argv) > 1 else 6017
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", port)); s.listen(1); s.settimeout(120)
try:
    c, _ = s.accept()
    while c.recv(65536):
        pass
except Exception:
    pass
