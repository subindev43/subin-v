#pragma once
#include <stdint.h>
#include <stdbool.h>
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
// Native Metal renderer (Source/MetalRenderer): executes the game's graphics command ring directly on Metal.
bool PGMetalRendererAvailable(void);
void PGMetalRendererAttachLayer(void *layer);
void PGStartMetalRenderer(void *memory, uint64_t memorySize, uint64_t ring, uint64_t ringSize);
double PGMetalRendererFPS(void);
// Minimum time each frame stays on screen (1/cap), 0 to present as soon as possible.
void PGMetalRendererSetPresentInterval(double seconds);
// Output upscaler: 0 = Off, 1 = Sharpen (fast 5-tap CAS), 2 = MetalFX Spatial Scaler (iOS 16+).
void PGMetalRendererSetUpscaler(int mode, int outputWidth, int outputHeight);
void PGMetalRendererSetReShade(const PGReShadeUniforms *params);
void PGMetalRendererCapture(const char *name);
#ifdef __cplusplus
}
#endif
