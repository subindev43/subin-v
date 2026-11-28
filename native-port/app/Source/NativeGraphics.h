#pragma once
#include <stdint.h>
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif
void PGCaptureNativeFrame(const char *name);
double PGRenderedFramesPerSecond(void);
void PGSetPresentPacing(double seconds);
void PGSetAdaptiveSync(bool enabled, int maxRefreshHz);
void PGAttachMetalLayer(void *layer);
void PGStartGraphics(void *memory,uint64_t memorySize,uint64_t ring,uint64_t ringSize,uint64_t debug);
// The GPU samples BC textures as they are (otherwise they are decoded, about 4 times larger).
int PGGPUReadsBC(void);
// The GPU keeps streamed textures compressed (either native BC or ETC2/EAC transcode).
int PGGPUCompressedTextures(void);
#ifdef __cplusplus
}
#endif
