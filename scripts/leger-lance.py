"""Lance le moteur sans affichage sur deux coeurs au plus (place legere), et l'arrete au-dela du delai.
A lancer apres leger_token_take (scripts/leger-token.sh). Ecrit par la direction du son.
usage : leger-lance.py <secondes> <journal> <programme> [args...]"""
import ctypes, os, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from arrets import noter_arret

# Arguments mal ranges : le journal s'ouvre en ecriture, il viderait le programme ou le script nomme a sa place (01/01/2027).
NEVER = (".exe", ".dll", ".gd", ".gdshader", ".tscn", ".tres", ".godot", ".py", ".sh", ".cmd", ".rs", ".md")
if len(sys.argv) < 4 or not sys.argv[1].replace(".", "", 1).isdigit() or sys.argv[2].lower().endswith(NEVER):
    sys.exit("LEGER: REFUSED, usage : leger-lance.py <secondes> <journal> <programme> [args...]")

k = ctypes.windll.kernel32
k.GetCurrentProcess.restype = ctypes.c_void_p
k.SetProcessAffinityMask.argtypes = (ctypes.c_void_p, ctypes.c_size_t)
if not k.SetProcessAffinityMask(k.GetCurrentProcess(), int(os.environ.get("LEGER_COEURS", "0xF000"), 16)):  # les deux coeurs de la place, enfants compris
    sys.exit("LEGER: affinite refusee")
with open(sys.argv[2], "wb") as log:
    # 0x04000000 : Windows ecrit son rapport si le moteur plante (voir lance-rapport.py).
    p = subprocess.Popen(sys.argv[3:], stdin=subprocess.DEVNULL, stdout=log, stderr=log, creationflags=0x04000000)
    try:
        code = p.wait(float(sys.argv[1]))
        if code & 0xFFFFFFFF >= 0xC0000000:
            log.write(b"\nLANCE: crashed 0x%08X\n" % (code & 0xFFFFFFFF))
            noter_arret(code, sys.argv[3:])
        sys.exit(code)
    except subprocess.TimeoutExpired:
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(p.pid)], capture_output=True)
        log.write(b"\nLEGER: delai depasse, moteur arrete\n")
        sys.exit(124)
