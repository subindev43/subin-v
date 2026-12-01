#pragma once
#include <stdint.h>
#ifndef PG_RESHADE_UNIFORMS_DEFINED
#define PG_RESHADE_UNIFORMS_DEFINED
typedef struct {
  int32_t enabled;
  float exposure;
  float contrast;
  float saturation;
  float vibrance;
  float curves;
  float bloom;
  float sharpen;
  float vignette;
  float warmth;
  float tint;
  float filmic;
} PGReShadeUniforms;
#endif
#ifdef __cplusplus
extern "C" {
#endif
void PGCaptureNativeFrame(const char *name);
double PGRenderedFramesPerSecond(void);
void PGSetPresentPacing(double seconds);
void PGSetUpscaler(int mode, int outputWidth, int outputHeight);
void PGSetReShade(const PGReShadeUniforms *params);
void PGAttachMetalLayer(void *layer);
void PGStartGraphics(void *memory,uint64_t memorySize,uint64_t ring,uint64_t ringSize,uint64_t debug);
// The GPU samples BC textures as they are (otherwise they are decoded, about 4 times larger).
int PGGPUReadsBC(void);
// The GPU keeps streamed textures compressed (either native BC or ETC2/EAC transcode).
int PGGPUCompressedTextures(void);
#ifdef __cplusplus
}
#endif
