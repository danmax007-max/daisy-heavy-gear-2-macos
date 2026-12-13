/*
 * Minimal uncompressed 32-bit x86 PE32 stub for Activision Dxver.dll
 * Reports DirectX 6.1 (0x601 / 4.06.02.0436) installed.
 *
 * Exact calling conventions verified from disassembly of Dxver.dll.bak and shell.dll:
 *   @1 DirectXInstalled_3()                          -> 0 args, returns 1
 *   @2 DirectXInstalled_3a()                         -> 0 args, returns 1
 *   @3 DirectXInstalled_5()                          -> 0 args, returns 1
 *   @4 GetTheVersion(const char *path, char *out)    -> __cdecl (ret)
 *   @5 VersionCompare(const char *a, const char *b)  -> __cdecl (ret)
 *   @6 MicrosoftDirectXInstalled2(uint32_t *rev)     -> __stdcall (ret 4)
 *   @7 MicrosoftDirectXInstalled3(uint32_t *v, uint32_t *r) -> __stdcall (ret 8)
 *   @8 MicrosoftDirectXInstalled(uint32_t *ver)      -> __stdcall (ret 4)
 */

#include <stdint.h>

#define BOOL int
#define TRUE 1
#define WINAPI __attribute__((stdcall))
#define CDECL  __attribute__((cdecl))

#define DX_VER_61 0x0601u

BOOL WINAPI DllMain(void *hinstDLL, uint32_t fdwReason, void *lpvReserved) {
    (void)hinstDLL;
    (void)fdwReason;
    (void)lpvReserved;
    return TRUE;
}

CDECL int DirectXInstalled_3(void) {
    return 1;
}

CDECL int DirectXInstalled_3a(void) {
    return 1;
}

CDECL int DirectXInstalled_5(void) {
    return 1;
}

CDECL int GetTheVersion(const char *filename, char *outBuf) {
    (void)filename;
    if (outBuf) {
        static const char ver[] = "4.06.02.0436";
        for (int i = 0; i < (int)sizeof(ver); i++) outBuf[i] = ver[i];
    }
    return 1;
}

CDECL int VersionCompare(const char *s1, const char *s2) {
    (void)s1;
    (void)s2;
    return 0;
}

WINAPI uint32_t MicrosoftDirectXInstalled(uint32_t *pdwDXVersion) {
    if (pdwDXVersion) *pdwDXVersion = DX_VER_61;
    return 1;
}

WINAPI uint32_t MicrosoftDirectXInstalled2(uint32_t *pdwDXRevision) {
    if (pdwDXRevision) *pdwDXRevision = 0;
    return DX_VER_61;
}

WINAPI uint32_t MicrosoftDirectXInstalled3(uint32_t *pdwDXVersion, uint32_t *pdwDXRevision) {
    if (pdwDXVersion) *pdwDXVersion = DX_VER_61;
    if (pdwDXRevision) *pdwDXRevision = 0;
    return DX_VER_61;
}
