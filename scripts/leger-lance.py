"""Lance le moteur sans affichage sur deux coeurs au plus (place legere), et l'arrete au-dela du delai.
A lancer apres leger_token_take (scripts/leger-token.sh). Ecrit par la direction du son.
usage : leger-lance.py <secondes> <journal> <programme> [args...]"""
import ctypes, os, subprocess, sys

k = ctypes.windll.kernel32
k.GetCurrentProcess.restype = ctypes.c_void_p
k.SetProcessAffinityMask.argtypes = (ctypes.c_void_p, ctypes.c_size_t)
if not k.SetProcessAffinityMask(k.GetCurrentProcess(), int(os.environ.get("LEGER_COEURS", "0xF000"), 16)):  # les deux coeurs de la place, enfants compris
    sys.exit("LEGER: affinite refusee")
with open(sys.argv[2], "wb") as log:
    p = subprocess.Popen(sys.argv[3:], stdin=subprocess.DEVNULL, stdout=log, stderr=log)
    try:
        sys.exit(p.wait(float(sys.argv[1])))
    except subprocess.TimeoutExpired:
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(p.pid)], capture_output=True)
        log.write(b"\nLEGER: delai depasse, moteur arrete\n")
        sys.exit(124)
