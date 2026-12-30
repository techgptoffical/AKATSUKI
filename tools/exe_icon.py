"""Puts an .ico into a finished Windows program: exe_icon.py <program.exe> <picture.ico>. Uses the resource functions of Windows itself."""
import ctypes, struct, sys
from ctypes import wintypes as w
K = ctypes.WinDLL("kernel32", use_last_error=True); K.BeginUpdateResourceW.restype = w.HANDLE; K.BeginUpdateResourceW.argtypes = [w.LPCWSTR, w.BOOL]
K.UpdateResourceW.argtypes = [w.HANDLE, ctypes.c_void_p, ctypes.c_void_p, w.WORD, ctypes.c_char_p, w.DWORD]; K.EndUpdateResourceW.argtypes = [w.HANDLE, w.BOOL]
K.LoadLibraryExW.restype = w.HMODULE; K.LoadLibraryExW.argtypes = [w.LPCWSTR, w.HANDLE, w.DWORD]; K.FreeLibrary.argtypes = [w.HMODULE]
exe, ico = sys.argv[1:]; b = open(ico, "rb").read(); n = struct.unpack_from("<HHH", b)[2]
CB = ctypes.WINFUNCTYPE(w.BOOL, w.HMODULE, ctypes.c_void_p, ctypes.c_void_p, w.WORD, w.LPARAM); CN = ctypes.WINFUNCTYPE(w.BOOL, w.HMODULE, ctypes.c_void_p, ctypes.c_void_p, w.LPARAM)
K.EnumResourceNamesW.argtypes = [w.HMODULE, ctypes.c_void_p, CN, w.LPARAM]; K.EnumResourceLanguagesW.argtypes = [w.HMODULE, ctypes.c_void_p, ctypes.c_void_p, CB, w.LPARAM]
old = []; keep = []; h = K.LoadLibraryExW(exe, None, 2)            # as data only: nothing of it runs
def name(mod, t, nm, _):
    nm_ = nm if nm < 65536 else ctypes.wstring_at(nm); K.EnumResourceLanguagesW(mod, t, nm, CB(lambda m, t2, n2, lang, p: (old.append((t, nm_, lang)), 1)[1]), 0); return 1
for t in (3, 14): K.EnumResourceNamesW(h, t, CN(name), 0)
K.FreeLibrary(h); group = next((o for o in old if o[0] == 14), (14, 1, 1033))
def ptr(v):
    if isinstance(v, int): return v
    keep.append(ctypes.create_unicode_buffer(v)); return ctypes.addressof(keep[-1])
u = K.BeginUpdateResourceW(exe, False); assert u, ctypes.get_last_error()
for t, nm, lang in old: assert K.UpdateResourceW(u, t, ptr(nm), lang, None, 0)
d = struct.pack("<HHH", 0, 1, n)
for i in range(n):
    e = struct.unpack_from("<BBBBHHII", b, 6 + 16 * i); p = b[e[7]:e[7] + e[6]]; assert K.UpdateResourceW(u, 3, i + 1, group[2], p, len(p)); d += struct.pack("<BBBBHHIH", *e[:7], i + 1)
assert K.UpdateResourceW(u, 14, ptr(group[1]), group[2], d, len(d)); assert K.EndUpdateResourceW(u, False), ctypes.get_last_error()
print(exe, "icon replaced by", ico, f"({n} sizes)")
