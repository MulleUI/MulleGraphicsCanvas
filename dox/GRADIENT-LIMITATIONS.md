# Gradient limitations

Status: open, partially resolved  
Date: 2026-11-10  
Components: `MulleGraphicsCanvas`, `MulleCG`, `mulle-nanovg` (GL backend)  
Reproducer: `mulle-nanovg/demo/src/main-linux-gl-stops.c`

## Summary

Canvas gradients are limited to two colors, because `MulleGraphicsCanvasPaint`
keeps only `_innerColor`/`_outerColor`, and MulleCG's gradient function table
entries pass exactly two colors down to the backend. Everything else in
`addColorStop:` is discarded (`MulleGraphicsCanvasPaint.m`, offsets other than
0.0 and 1.0 are ignored).

A multi stop linear gradient now exists one layer down, in the nanovg GL
backend, and is verified visually. It is **not** yet reachable from
MulleGraphicsCanvas, and it does **not** by itself give HTML5 canvas parity:
radial gradients with an offset inner circle, conic gradients and
gradient-filled text are still missing.

| Requirement                            | State                                        |
| -------------------------------------- | -------------------------------------------- |
| Linear gradient, N stops               | done in nanovg GL, not wired into MulleCG    |
| Stop interpolation (premultiplied sRGB) | done                                         |
| Hard stops (coincident offsets)        | done                                         |
| Gradient fills and strokes             | done                                         |
| Radial, concentric only                | possible today (2 colors), not stops-aware   |
| Radial, offset inner circle (cone)     | missing, needs new shader math               |
| Conic gradient                         | missing everywhere                           |
| Gradient filled text                   | missing, nanovg text path ignores paints     |
| Degenerate linear gradient paints nothing | missing, we paint a fallback ramp         |
| Backends other than GL                 | missing (rlgl, Vulkan, D3D11)                |

## The multi stop linear paint (implemented)

`mulle-nanovg` grew a paint type that samples its colors from a 1D lookup
table instead of mixing two colors:

```c
int      nvgCreateGradientLUT(NVGcontext *ctx,
                              const NVGcolor *colors, const float *stops,
                              int nstops, int width);

NVGpaint nvgLinearGradientLUT(NVGcontext *ctx,
                              float sx, float sy, float ex, float ey,
                              int lutImage);
```

- `nvgCreateGradientLUT` bakes the stops into a `width x 1` premultiplied RGBA
  image. Colors are premultiplied and interpolated in straight sRGB byte
  space, which is what the HTML5 spec asks for. The ramp is sampled at texel
  centers, so the GPU's own linear filtering reproduces it.
- Coincident offsets produce hard stops: a zero length segment jumps to the
  upper color.
- `nvgLinearGradientLUT` uses the same geometry math as `nvgLinearGradient`
  (axis aligned transform, `extent`, `feather`), so the shader's existing
  ramp parameter `d` is reused unchanged.
- The paint stores the LUT in a new `NVGpaint.gradientImage` field. The fill
  fragment shader has one new branch, paint type `NSVG_SHADER_FILLGRADLUT`
  (6), which reads `texture(tex, vec2(d, 0.5))` and multiplies the LUT color
  by `innerCol` (tint and global alpha) exactly like the image branch does.
- No fragment uniform layout change was needed: the LUT rides on the existing
  `tex` sampler and `call->image`. That matters because the non-UBO GL path
  packs uniforms into `frag[11]` with fixed `#define` indices, and GLES2
  cannot index arrays dynamically.
- A paint without `gradientImage` still compiles to the old
  `mix(innerCol, outerCol, d)`. Two color gradients are unchanged in cost,
  output and precision.

Verified with `mulle-nanovg/demo/src/main-linux-gl-stops.c`, which writes
`demo/gradient-stops.png`: 5 stop horizontal, 7 stop vertical, 2 stop
reference, 3 stop diagonal with alpha, hard stops, and a 5 stop gradient
stroke.

## HTML5 canvas gap analysis

### Covered by the LUT paint

- `createLinearGradient(x0, y0, x1, y1)` with any number of `addColorStop`
  calls and arbitrary offsets.
- Interpolation between adjacent stops in premultiplied sRGB.
- Hard stops at coincident offsets.
- Transparent stops.
- Fill and stroke, current user space at paint time, `globalAlpha`.

### Missing: radial with a non concentric inner circle

`createRadialGradient(x0, y0, r0, x1, y1, r1)` allows the inner circle to be
offset and to have a different radius, producing a cone-like ramp. nanovg's
radial gradient is concentric only (`cx, cy, inr, outr`, encoded as an extent
plus radius and evaluated with `sdroundrect`). The cone case cannot be
expressed with that SDF; it needs its own per-pixel solution of

    |P - C(t)| = r(t),  C(t) = C0 + t*(C1 - C0),  r(t) = r0 + t*(r1 - r0)

which is a quadratic in `t`. The concentric case (`x0 == x1 && y0 == y1`, or
`r0 == r1` with coincident centers) keeps working with the current math.

### Missing: conic gradients

`createConicGradient(startAngle, x, y)` has no counterpart in nanovg, MulleCG
or Canvas (no symbol containing "conic" in any of the three). It needs a new
paint type whose ramp parameter is `atan2` based, plus LUT sampling.

### Missing: gradient filled text

Text is rendered through the triangles path (`NSVG_SHADER_IMG`,
`NSVG_SHADER_CLEARTYPE`, `NSVG_SHADER_EMOJI`), which only uses `innerCol`. The
fill shader never runs for glyphs, so `setFillPaint:` + `fillTextUTF8String:`
cannot be gradient filled today. Options: a gradient branch for the text
shader, or render text to an alpha mask and composite the gradient through it
(the same mask texture that path clipping needs).

### Missing: degenerate linear gradient semantics

Per spec, if `x0 == x1 && y0 == y1` the gradient paints nothing. Our path
takes the `d < 0.0001` fallback (vertical direction, zero length) and paints a
ramp. This has to be handled in MulleCG/Canvas by not producing a paint at
all; the shader should not grow a special case for it.

### Precision and fidelity caveats

- A LUT samples a piecewise linear function at texel centers and the GPU
  interpolates between them, so the function is reproduced exactly inside a
  segment, but every kink is smeared over one texel. At 256 texels over a
  1000 px gradient a hard stop becomes a roughly 4 px blend. HTML5 is exact.
  Mitigations: default to 512 or 1024 texels (4 KB, negligible), and/or snap
  stop positions to texel edges while building the LUT.
- The LUT is 8 bit per channel, which is no worse than the framebuffer, but it
  does not improve on it either. Very long, very subtle ramps can band; the
  analytic 2 stop path cannot.
- Keep the analytic path for 2 stops so the common case stays exact and free.

## Work remaining

### mulle-nanovg (GL first)

1. Optional: `nvgRadialGradientLUT` and `nvgBoxGradientLUT`. The shader branch
   is already shared, these are geometry wrappers only (`box` is genuinely
   useful, the concentric `radial` too).
2. Two circle radial paint type with offset inner circle (see formula above).
3. Conic paint type.
4. LUT precision: texel size default and/or stop edge snapping.
5. Parity for `nanovg_rlgl.h`, `nanovg_vk.h` (needs SPIR-V `fill.frag.inc`
   regeneration) and the D3D11 blobs. Until then a LUT paint renders flat
   white there, so it must not be used outside GL.

### MulleCG

6. Stops carrying paint or gradient object: the function table entries
   `setFillLinearGradient`/`setStrokeLinearGradient` and the radial/box
   variants take exactly two colors, so there is nowhere to put a stop table.
   Either add stops carrying entry points or pass the `CGGradient` down.
   `CGGradient.h` currently documents the two color limitation in its own
   header comment: "The CGGradient currently is just two colors, though the
   interface allows more, due to limitations in nanovg."
7. LUT caching: build one LUT per distinct (colors, offsets) gradient and
   reuse it, instead of uploading a texture per fill. Invalidate when a
   `CGGradient` is mutated by a later `addColorStop:`.
8. Fallback for backends without LUT support (`null`, and until 5 is done the
   Vulkan/rlgl/D3D11 backends): collapse to the first and last stop, and
   document it.
9. Degenerate gradient handling and stop validation (offsets outside 0.0 ...
   1.0 are an error in the canvas API).

### MulleGraphicsCanvas

10. `MulleGraphicsCanvasPaint` needs stop storage (`addColorStop:` currently
    drops everything but 0.0 and 1.0) and must apply the stops paint in
    `applyFillToContext:`/`applyStrokeToContext:`.
11. Gradient object lifetime: canvas gradients are live objects, so a stop
    added after the first use must affect subsequent paints. That is a cache
    invalidation problem, not a render problem.
12. `fillTextUTF8String:` with a paint, once text can take a gradient.

### Path clipping (shared prerequisite for gradient text)

13. There is no path clipping in MulleCG (only `CGContextScissor`,
    `CGContextIntersectScissor`, `CGContextResetScissor`), so a mask texture
    plus `CGCompositeOperationDestinationIn` is the route for both path
    clipping and gradient filled text.

## Verification status

- `mulle-nanovg/demo/src/main-linux-gl-stops.c` compiles warning free and was
  run headless with `xvfb-run`; the output PNG was inspected and is correct.
- The demo project's own `mulle-sde craft` fails at link for every demo,
  independent of this work: `libfreetyped.a` is linked after `-lpng -lz`, so
  `png_set_longjmp_fn` and `inflateEnd` stay unresolved. The checking run used
  a manually linked binary.
- `mulle-sde check` and `mulle-sde craft` in `mulle-nanovg` can currently fail
  in sourcetree sync: the entry `src/stb_image_resize2.h` deletes the file and
  re-fetches `https://raw.githubusercontent.com/nothings/stb/master/stb_image_resize2.h`,
  which returns 404 on all URL variants (other stb files return 200). The file
  was restored from git; the sourcetree URL needs fixing before the next
  clean/sync.
- Nothing was verified in MulleGraphicsCanvas itself, because the stops are not
  wired up yet.

## Open decisions

- Is HTML5 conic gradient in scope, or is linear plus radial enough for now?
- Radial: is the offset inner circle in scope, or only concentric?
- Gradient filled text: through a shader branch or through the mask composite?
- LUT width default, and whether hard stops must be pixel exact.
- Does Canvas have to run on Vulkan/rlgl/D3D11, or is GL/GLES the only target?
- Whether `CGGradient` becomes the stops carrying public type, or Canvas keeps
  its own gradient paint.
