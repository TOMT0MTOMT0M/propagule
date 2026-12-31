"""Lance un programme en laissant Windows écrire son rapport de plantage, et rend son code de sortie.

    python scripts/lance-rapport.py <programme> [arguments...]

Git Bash coupe ces rapports pour tout ce qu'il lance (SetErrorMode 0x3, hérité) : le jeu se fermait sans une ligne.
Ici le programme repart du réglage normal ; Windows dépose alors un .dmp dans %LOCALAPPDATA%/CrashDumps, que
`python scripts/lit-rapport.py` lit. Le programme meurt avec ce lanceur (`timeout`, arrêt de la tâche).
Un plantage est écrit sur la sortie : « LANCE: crashed 0xC0000005 », et dans out/studio/arrets.log de l'arbre principal.
"""
import ctypes
import subprocess
import sys
from ctypes import wintypes

from arrets import noter_arret

DEFAULT_ERROR_MODE = 0x04000000
KILL_ON_JOB_CLOSE = 0x2000
EXTENDED_LIMITS = 9

kernel = ctypes.WinDLL("kernel32", use_last_error=True)
kernel.CreateJobObjectW.restype = wintypes.HANDLE
kernel.CreateJobObjectW.argtypes = [ctypes.c_void_p, wintypes.LPCWSTR]
kernel.SetInformationJobObject.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD]
kernel.AssignProcessToJobObject.argtypes = [wintypes.HANDLE, wintypes.HANDLE]


def tied_job():
    """Un groupe qui ferme ses programmes quand ce lanceur disparaît."""
    job = kernel.CreateJobObjectW(None, None)
    limits = (ctypes.c_ubyte * 144)()  # JOBOBJECT_EXTENDED_LIMIT_INFORMATION ; LimitFlags à l'octet 16
    ctypes.c_uint32.from_buffer(limits, 16).value = KILL_ON_JOB_CLOSE
    if not job or not kernel.SetInformationJobObject(job, EXTENDED_LIMITS, limits, len(limits)):
        raise ctypes.WinError(ctypes.get_last_error())
    return job


def main():
    job = tied_job()
    # Nommées, sinon Windows ne transmet pas une sortie redirigée : le journal resterait vide.
    child = subprocess.Popen(
        sys.argv[1:], stdout=sys.stdout, stderr=sys.stderr, creationflags=DEFAULT_ERROR_MODE
    )
    if not kernel.AssignProcessToJobObject(job, int(child._handle)):
        print("LANCE: not tied to this launcher", flush=True)
    code = child.wait() & 0xFFFFFFFF
    if code >= 0xC0000000:
        print("LANCE: crashed 0x%08X" % code, flush=True)
        noter_arret(code, sys.argv[1:])
        return 139
    return code & 0xFF


sys.exit(main())
