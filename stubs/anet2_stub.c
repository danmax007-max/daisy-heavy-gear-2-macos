/*
 * Minimal uncompressed 32-bit x86 (__cdecl) single-player stub for Activision anet2.dll
 * Exports all 45 symbols imported by Heavy Gear 2.exe, hg2net.dll, shell.dll, and hg2sim.dll.
 *
 * Activision Anet dp_result_t codes:
 *   dp_RES_OK    = 0
 *   dp_RES_BUG   = 1
 *   dp_RES_EMPTY = 5
 */

#include <stdint.h>
#include <stddef.h>

static void zero_mem(void *p, size_t n) {
    volatile unsigned char *b = (volatile unsigned char *)p;
    for (size_t i = 0; i < n; i++) b[i] = 0;
}

#define BOOL int
#define TRUE 1
#define WINAPI __attribute__((stdcall))
#define DP_API __attribute__((cdecl))

#define DP_RES_OK    0
#define DP_RES_BUG   1
#define DP_RES_EMPTY 5

BOOL WINAPI DllMain(void *hinstDLL, uint32_t fdwReason, void *lpvReserved) {
    (void)hinstDLL;
    (void)fdwReason;
    (void)lpvReserved;
    return TRUE;
}

/* Internal/obfuscated Activision Anet2 helpers */
DP_API int _dala(void *a, void *b, void *c) {
    (void)a; (void)b; (void)c;
    return DP_RES_BUG;
}

DP_API int _daoot(void *a) {
    (void)a;
    return DP_RES_OK;
}

/* Initialization / Lifecycle / Cleanup */
DP_API int dpCreate(void **myDP, void *transport, void *params, char *thawFilename) {
    (void)transport; (void)params; (void)thawFilename;
    if (myDP) *myDP = 0;
    return DP_RES_BUG;
}

DP_API int dpDestroy(void *myDP, int flags) {
    (void)myDP; (void)flags;
    return DP_RES_OK;
}

DP_API int dpClose(void *myDP) {
    (void)myDP;
    return DP_RES_OK;
}

DP_API int dpOpen(void *myDP, void *s, void *cb, void *context) {
    (void)myDP; (void)s; (void)cb; (void)context;
    return DP_RES_BUG;
}

DP_API int dpFlush(void *myDP) {
    (void)myDP;
    return DP_RES_OK;
}

DP_API int dpReadyToFreeze(void *myDP) {
    (void)myDP;
    return DP_RES_OK;
}

/* Diagnostics & INI configuration */
DP_API int dpReportCrash(void *pExceptionInfo) {
    (void)pExceptionInfo;
    return DP_RES_OK;
}

DP_API int dp_enableDebugPrint(int enable) {
    (void)enable;
    return DP_RES_OK;
}

DP_API int dpini_SetFile(const char *filename) {
    (void)filename;
    return DP_RES_OK;
}

/* Enumeration & Discovery */
DP_API int dpEnumTransports(void *path, void *cb, void *context) {
    (void)path; (void)cb; (void)context;
    return DP_RES_EMPTY;
}

DP_API int dpEnumPorts(void *transport, void *ports, int maxports, int *nports) {
    (void)transport; (void)ports; (void)maxports;
    if (nports) *nports = 0;
    return DP_RES_EMPTY;
}

DP_API int dpEnumServers(void *myDP, int timeout, void *cb, void *context) {
    (void)myDP; (void)timeout; (void)cb; (void)context;
    return DP_RES_EMPTY;
}

DP_API int dpEnumSessions(void *myDP, void *sDesc, void *transport, int timeout, void *cb, void *context) {
    (void)myDP; (void)sDesc; (void)transport; (void)timeout; (void)cb; (void)context;
    return DP_RES_EMPTY;
}

DP_API int dpEnumPlayers(void *myDP, void *s, void *cb, void *context, int timeout) {
    (void)myDP; (void)s; (void)cb; (void)context; (void)timeout;
    return DP_RES_EMPTY;
}

DP_API int dpEnumGroups(void *myDP, void *s, void *cb, void *context, int timeout) {
    (void)myDP; (void)s; (void)cb; (void)context; (void)timeout;
    return DP_RES_EMPTY;
}

DP_API int dpEnumGroupPlayers(void *myDP, int groupId, void *s, void *cb, void *context, int timeout) {
    (void)myDP; (void)groupId; (void)s; (void)cb; (void)context; (void)timeout;
    return DP_RES_EMPTY;
}

/* Queries / Capabilities / Session Info */
DP_API int dpGetCaps(void *myDP, void *info, int flags) {
    (void)myDP; (void)info; (void)flags;
    return DP_RES_BUG;
}

DP_API int dpGetAppVersion(void *myDP, void *appParam) {
    (void)myDP; (void)appParam;
    return DP_RES_BUG;
}

DP_API int dpDownloadUpdate(void *myDP, void *appParam) {
    (void)myDP; (void)appParam;
    return DP_RES_BUG;
}

DP_API int dpGetCurrentHostId(void *myDP, uint16_t *pId) {
    (void)myDP;
    if (pId) *pId = 0;
    return DP_RES_BUG;
}

DP_API int dpGetCurrentTransportInfo(void *myDP, void *info, void *size) {
    (void)myDP; (void)info; (void)size;
    return DP_RES_BUG;
}

DP_API int dpGetSessionDesc(void *myDP, void *buf, uint32_t *pSize) {
    (void)myDP;
    if (buf && pSize && *pSize > 0 && *pSize <= 4096) zero_mem(buf, *pSize);
    return DP_RES_BUG;
}

DP_API int dpSetSessionDesc(void *myDP, void *buf, int flags) {
    (void)myDP; (void)buf; (void)flags;
    return DP_RES_BUG;
}

DP_API int dpGetSessionId(void *myDP, void *sess, char *id, int *len) {
    (void)myDP; (void)sess;
    if (id && len && *len > 0 && *len <= 256) zero_mem(id, (size_t)*len);
    if (len) *len = 0;
    return DP_RES_BUG;
}

DP_API int dpNumPlayers(void *myDP) {
    (void)myDP;
    return 0;
}

/* Players & Groups */
DP_API int dpCreatePlayer(void *myDP, void *cb, void *context, char *name) {
    (void)myDP; (void)cb; (void)context; (void)name;
    return DP_RES_BUG;
}

DP_API int dpDestroyPlayer(void *myDP, int id) {
    (void)myDP; (void)id;
    return DP_RES_OK;
}

DP_API int dpCreateGroup(void *myDP, void *id, char *name) {
    (void)myDP; (void)id; (void)name;
    return DP_RES_BUG;
}

DP_API int dpDestroyGroup(void *myDP, int id) {
    (void)myDP; (void)id;
    return DP_RES_OK;
}

DP_API int dpAddPlayerToGroup(void *myDP, int groupId, int playerId) {
    (void)myDP; (void)groupId; (void)playerId;
    return DP_RES_BUG;
}

DP_API int dpDeletePlayerFromGroup(void *myDP, int groupId, int playerId) {
    (void)myDP; (void)groupId; (void)playerId;
    return DP_RES_BUG;
}

DP_API int dpEnableNewPlayers(void *myDP, int enable) {
    (void)myDP; (void)enable;
    return DP_RES_OK;
}

DP_API int dpGetPlayerName(void *myDP, int id, char *buf, int buflen) {
    (void)myDP; (void)id;
    if (buf && buflen > 0) buf[0] = '\0';
    return DP_RES_BUG;
}

DP_API int dpSetPlayerName(void *myDP, int id, char *name) {
    (void)myDP; (void)id; (void)name;
    return DP_RES_BUG;
}

DP_API int dpGetPlayerData(void *myDP, int id, int key, void *buf, uint32_t *buflen, int flags) {
    (void)myDP; (void)id; (void)key; (void)flags;
    if (buf && buflen && *buflen > 0 && *buflen <= 4096) zero_mem(buf, *buflen);
    if (buflen) *buflen = 0;
    return DP_RES_EMPTY;
}

DP_API int dpSetPlayerData(void *myDP, int id, int key, void *buf, uint32_t buflen, int flags) {
    (void)myDP; (void)id; (void)key; (void)buf; (void)buflen; (void)flags;
    return DP_RES_BUG;
}

DP_API int dpSetPlayerBlob(void *myDP, int id, void *blob, uint32_t bloblen) {
    (void)myDP; (void)id; (void)blob; (void)bloblen;
    return DP_RES_BUG;
}

/* Messaging & Game Server */
DP_API int dpSend(void *myDP, int idFrom, int idTo, int flags, void *buffer, uint32_t size) {
    (void)myDP; (void)idFrom; (void)idTo; (void)flags; (void)buffer; (void)size;
    return DP_RES_BUG;
}

DP_API int dpReceive(void *myDP, int *idFrom, int *idTo, int flags, void *buffer, uint32_t *size) {
    (void)myDP; (void)idFrom; (void)idTo; (void)flags; (void)buffer;
    if (size) *size = 0;
    return DP_RES_EMPTY;
}

DP_API int dpSetGameServer(void *myDP, char *masterHostName) {
    (void)myDP; (void)masterHostName;
    return DP_RES_BUG;
}

DP_API int dpSetGameServerEx(void *myDP, char *masterHostName, int sessiontype) {
    (void)myDP; (void)masterHostName; (void)sessiontype;
    return DP_RES_BUG;
}

DP_API int dpSetPingIntervals(void *myDP, int piggybackPingInterval, int forcedPingInterval) {
    (void)myDP; (void)piggybackPingInterval; (void)forcedPingInterval;
    return DP_RES_OK;
}

DP_API int dpRequestObjectDeltas(void *myDP, int enable, void *key, int keylen) {
    (void)myDP; (void)enable; (void)key; (void)keylen;
    return DP_RES_BUG;
}
