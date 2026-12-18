# Gradient limitations

Status: linear multi stop gradients are supported end to end  
Date: 2026-11-10  
Components: `MulleGraphicsCanvas`, `MulleCG`, `MulleCGNanovg`, `mulle-nanovg` (GL backend)  
Reproducers: `demo/src/main-kitchen-sink.m` (gradients panel), `mulle-nanovg/demo/src/main-linux-gl-stops.c`

## Summary

Canvas gradients used to be limited to two colors: `MulleGraphicsCanvasPaint`
kept only `_innerColor`/`_outerColor`, and MulleCG's gradient function table
entries passed exactly two colors down to the backend.

That is fixed for **linear** gradients. `addColorStop:` keeps every stop, the
stops travel through MulleCG into the nanovg GL backend, which bakes them into
a cached 1D lookup texture that the gradient shader samples. Two stop
gradients still take the old analytic `mix()` path, unchanged in cost and
precision.

Radial, box and conic gradients are still two color, and gradient filled text
is still unsupported. Those are postponed, not planned away.

| Requirement                            | State                                        |
| -------------------------------------- | -------------------------------------------- |
| Linear gradient, N stops               | supported (Canvas -> MulleCG -> nanovg GL)   |
| Stop interpolation (premultiplied sRGB) | supported                                    |
| Hard stops (coincident offsets)        | supported                                    |
| Gradient fills and strokes             | supported                                    |
| Radial / box gradient, N stops          | not supported, collapses to first/last stop  |
| Radial, offset inner circle (cone)     | missing, needs new shader math               |
| Conic gradient                         | missing everywhere                           |
| Gradient filled text                   | missing, nanovg text path ignores paints     |
| Degenerate linear gradient paints nothing | missing, we paint a fallback ramp         |
| Backends other than GL                 | fall back to two colors                      |

## How it works

### mulle-nanovg (GL)

```c
int      nvgCreateGradientLUT(NVGcontext *ctx,
                              const NVGcolor *colors, const float *stops,
                              int nstops, int width);

NVGpaint nvgLinearGradientLUT(NVGcontext *ctx,
                              float sx, float sy, float ex, float ey,
                              int lutImage);
```

- `nvgCreateGradientLUT` bakes the stops into a `width x 1` premultiplied RGBA
  image. Colors are premultiplied and interpolated in sRGB byte space, which
  is what the HTML5 spec asks for. The ramp is sampled at texel centers, so
  the GPU's own linear filtering reproduces it.
- Coincident offsets produce hard stops: a zero length segment jumps to the
  upper color.
- `nvgLinearGradientLUT` uses the same geometry math as `nvgLinearGradient`
  (axis aligned transform, `extent`, `feather`), so the shader's existing
  ramp parameter `d` is reused unchanged.
- The paint stores the LUT in `NVGpaint.gradientImage`. The fill fragment
  shader has one new branch, paint type `NSVG_SHADER_FILLGRADLUT` (6), which
  reads `texture(tex, vec2(d, 0.5))` and multiplies the LUT color by
  `innerCol` (tint and global alpha), like the image branch does.
- No fragment uniform layout change: the LUT rides on the existing `tex`
  sampler and `call->image`. That matters because the non-UBO GL path packs
  uniforms into `frag[11]` with fixed `#define` indices, and GLES2 cannot
  index arrays dynamically.
- A paint without `gradientImage` still compiles to the old
  `mix(innerCol, outerCol, d)`.

### MulleCG

- `CGFunctionTable` grew `setFillLinearGradientStops` and
  `setStrokeLinearGradientStops`, taking `CGColor *colors`, `CGFloat
  *locations`, `NSUInteger count`.
- `CGContextSetFillLinearGradientStops` / `CGContextSetStrokeLinearGradientStops`
  are the inline front ends. If a backend has no stops entry, they fall back
  to `colors[0]` and `colors[count - 1]`, so a missing backend degrades to
  two colors instead of failing.
- `_CGMultiColorGradient` (`CGGradient+CGPaintable.m`) no longer collapses to
  `startColor`/`endColor`: it forwards all stops, after applying the paint
  alpha to every color. Note that `_CGMultiColorGradient` positions its stops
  with the first at 0.0 and the last at 1.0, inner locations from the stored
  array.
- The null backend traces the new calls.

### MulleCGNanovg

- `_setFillLinearGradientStops` / `_setStrokeLinearGradientStops` resolve the
  stops to a LUT image and set a `mvgLinearGradientLUT` paint.
- LUT images are cached **by content** (colors + locations), 16 entries, least
  recently used evicted and its texture deleted. A 16 stop gradient animation
  reuses one texture instead of uploading one per frame.
- LUT width is 256 texels. Because the cache is keyed by content, mutating a
  gradient object produces a new LUT, so the cache never serves stale colors.
- Known caveat: the cache is keyed by the backend context pointer and has no
  context destruction hook. If a context is deleted and a new one happens to
  get the same address, a cached image id could be reused in the new context.
  Single context programs are unaffected. Fixing this needs a purge call from
  the backend context teardown, or a generation counter per context.

### MulleGraphicsCanvas

- `MulleGraphicsCanvasPaint` stores its stops (`struct
  MulleGraphicsCanvasPaintStop`, sorted by offset, stable for equal offsets),
  keeps `innerColor`/`outerColor` in sync with the first and last stop for the
  two color fallback, and frees the array in `dealloc`.
- `applyFillToContext:`/`applyStrokeToContext:` use the analytic two color
  path for up to 2 stops and the stops entry for more. Up to 16 stops are
  passed from the stack, more are allocated temporarily.
- Accessors `numberOfColorStops`, `offsetOfColorStopAtIndex:` and
  `colorOfColorStopAtIndex:` were added for tests and the JS bridge.

## Fidelity caveats

- A LUT samples a piecewise linear function at texel centers and the GPU
  interpolates between them, so the function is reproduced exactly inside a
  segment, but every kink is smeared over one texel. At 256 texels over a
  1000 px gradient a hard stop becomes a roughly 4 px blend. HTML5 is exact.
  Mitigations: raise the LUT width, and/or snap stop positions to texel edges
  while building the LUT.
- The LUT is 8 bit per channel, which is no worse than the framebuffer, but it
  does not improve on it either. Very long, very subtle ramps can band; the
  analytic 2 stop path cannot.
- Two stops never take the LUT path, so the common case stays exact and free.

## Work remaining

### mulle-nanovg (GL first)

1. `nvgRadialGradientLUT` and `nvgBoxGradientLUT`. The shader branch is already
   shared, these are geometry wrappers only. The box gradient is useful, the
   concentric radial too.
2. Two circle radial paint type with offset inner circle. Needs a per pixel
   solution of `|P - C(t)| = r(t)` with `C(t) = C0 + t*(C1 - C0)` and
   `r(t) = r0 + t*(r1 - r0)`, i.e. a quadratic in `t`.
3. Conic paint type, ramp parameter `atan2`.
4. LUT precision: texel width and/or stop edge snapping.
5. Parity for `nanovg_rlgl.h`, `nanovg_vk.h` (needs SPIR-V `fill.frag.inc`
   regeneration) and the D3D11 blobs. Until then a LUT paint renders flat
   white there. `MulleCGNanovg` only puts a LUT in a GL paint, so other
   backends currently never see one, but the guard is by backend, not by
   capability.

### MulleGraphicsCanvas

6. Radial and box gradients: `MulleGraphicsCanvasPaint` already collects all
   stops for them too, but they are applied with `innerColor`/`outerColor`
   only. Anything beyond two stops is silently collapsed to first/last. Either
   extend the API once the backend has radial/box LUT paints, or clamp/report.
7. Gradient filled text (nanovg text goes through the triangles path and only
   uses `innerCol`). Needs either a gradient branch for the text shader or a
   mask composite. Path clipping via a mask texture now exists, see
   `dox/PATH-CLIPPING.md`; gradient filled text can build on it, but the text
   paint itself is still the open part.

### Open decisions

- Is HTML5 conic gradient in scope, or is linear plus radial enough for now?
- Radial: is the offset inner circle in scope, or only concentric?
- Gradient filled text: shader branch or mask composite?
- LUT width default, and whether hard stops must be pixel exact.
- Does Canvas have to run on Vulkan/rlgl/D3D11, or is GL/GLES the only target?
- Whether `CGGradient`'s public API should gain an explicit stops entry point.

## Open: specks on the path start corner

The multi stop pills in `demo/src/main-kitchen-sink.m` draw a one pixel wide arc
of greenish specks along their top left rounded corner, about eight pixels per
pill, values from `(20, 211, 37)` up to `(14, 255, 31)`. Two colour gradients in
the same panel are clean. It is visible in `demo/kitchen-sink.png` at
`x=456..461,y=253..261` (left pill) and `x=648..653,y=253..261` (right pill).

Measured with the demo binary and `magick ... rgb:` pixel dumps:

- Forcing the `NSVG_SHADER_FILLGRADLUT` branch to output opaque red turns the
  specks red, so those fragments really do run the LUT branch.
- An all grey LUT reproduces the identical green, and the two pills (which use
  two different LUTs) show *identical* values at the same relative position,
  `(14, 255, 31)` at both `x=456,y=261` and `x=648,y=261`. The value is
  therefore not a texel of either LUT.
- Building the context without `NVG_ANTIALIAS` removes them completely, and the
  same multi stop fill on a plain rectangle (no rounded corners) is clean, so
  the specks come from the anti aliasing fringe strip along the corner arc.
- Moving both pills 40 points down moves the specks with them, so they are bound
  to the corner geometry, not to something else that happens to sit there. This
  mattered because the signature `(11, 255, 27)` looks like a ClearType subpixel
  value, and the font atlas is the other RGBA texture in the frame.
- Rewriting the gradient coordinate (dropping the 1e5 box, `pt.y / extent.y`, a
  NaN safe `clamp`), guarding `strokeAlpha` against NaN, and changing the
  `sdroundrect` form all leave the pixels byte for byte unchanged.
- Only two LUT draws happen per frame, each with a correct 256x1 RGBA texture
  and a white tint (`innerCol`), so the paint and texture state are right.
- Filling the same rounded rect again with an opaque colour afterwards removes
  most of the green. That is the overlay's own opaque interior covering the
  pill, leaving the anti aliased ring outside it, not evidence of an earlier
  draw: in `glnvg__convexFill` the fan is drawn first and the fringe strip after
  it, so the fringe sits on top.

The demo's backend is `mulle-aex-gl`, which is not a GL wrapper but a software
GLES2 implementation with its own rasterizer (`src/rasterizer.c`), sampler
(`src/sampler_2d.c`, default min filter `s2d_nearest_mipmap_linear`, texture
completeness tracked in `is_complete_`) and fragment shader VM
(`src/sl_execution.c`). `llvmpipe` and `softpipe` producing the same pixels
therefore says nothing - Mesa is not involved. The standalone `mulle-nanovg` LUT
demo runs on Mesa GLES3 instead, which is why it is clean.

The per draw dump pins the artifact to one draw. For the five stop pill the body
arrives in one draw (its interior becomes `(231, 65, 51)`), and the corner arc
arrives in the *next* draw, which changes only 236 pixels in that region: the
path start corner turns green, from `(17, 106, 34)` at the outer edge to
`(14, 255, 31)` inside, while the far corner of the very same draw changes to
`(70, 104, 209)`. The first stop of that gradient is `0.90, 0.20, 0.20` (red) and
the last is `0.30, 0.35, 0.85` (blue violet), so the far end is roughly right
and the start corner is a saturated green that no stop in the gradient contains.

So it is not a stale or unbound texture - a single fringe only draw samples the
same LUT correctly at one end of the path and wrongly at the path start. That
points at how the fringe geometry feeds `d` for the LUT (`nvg__expandFill` gives
convex fringes `lu`/`ru` 0.5 to 1 and duplicates `verts[0]`/`verts[1]` to loop
the strip) or at aex-gl's sampler for the first fragment of the strip, not at the
Canvas layer.

Instrumenting aex-gl turned out to be easier than it first looked. The demo
takes `mulle-aex-gl` from a git node in its sourcetree
(`.mulle/etc/sourcetree/config`, `https://github.com/MulleUI/mulle-aex-gl.git`),
and mulle-fetch populates the stash by *hardlinking*, so the stash file and the
repository file share one inode. Working tree edits are therefore visible in the
stash immediately, with no commit and no fetch. The only trap is that
`mulle-sde craft` does not recompile a dependency that is already in the craft
order just because one of its sources got younger; you have to ask for it:

```bash
mulle-sde craft -q mulle-aex-gl      # -q skips the uptodate check
strings "$(mulle-sde dependency-dir)/lib/libmulle-aex-gl.a" | grep AEX_DRAW_DUMP
```

`gl_es2_impl.c`'s `perform_draw()` already had a per draw framebuffer dump
(`is_detailed_debug_frame_`, hard wired to `C:\temp\aex-debug`); it is now
hooked to `AEX_DRAW_DUMP=<dir>` (uncommitted, in the aex-gl working tree) and
works: one run of the kitchen sink demo writes 458 dumps (`draw-N.bmp`, 1280x800
32 bit BGRA, plus eight 160x110 dumps from the offscreen passes), and drawing
them down finds the offending draw as described above.

Next is to log `u`, `v` and the sampled texel in `sampler_2d.c` for the stray
fragments, to tell whether the wrong green comes from a bad `d` (geometry) or
from the sample itself.

### What the draw dump settled

- The fringe pass really does run the LUT branch: replacing the fetch in the
  type 6 shader with magenta turns the specks magenta too, `(195, 4, 199)` at the
  corner against `(242, 0, 243)` in the body.
- It is not a texture read. Building the LUT as a ramp (`R` = `u`) makes the
  pill body a clean ramp, `R` 0 at the start to 209 near the end, while the
  specks stay exactly `(20, 211, 37)` to `(14, 255, 31)`. Whatever produces them
  does not use the LUT contents.
- Tracing every fetch in `sampler_2d.c` shows none at all for those fragments,
  and no green result from a 256x1 texture anywhere in the frame. The only
  green fetches come from a 160x110 offscreen texture in a later draw.
- Guarding the sampler against non finite coordinates changes nothing, so `d`
  is not NaN either.

That leaves aex-gl's shader VM: for those fragments the texture fetch appears
not to execute and the following multiply uses a stale value. They belong to the
looped first vertex of the strip (`nvg__expandFill` duplicates `verts[0]` and
`verts[1]`), a degenerate triangle with undefined screen space derivatives -
the usual trigger for a skipped, derivative based LOD fetch.

Next: either make the VM initialise the fetch result and cope with a zero
derivative, or stop emitting the degenerate loop triangle in `nvg__expandFill`.
The second is testable from the nanovg side without understanding the VM.

This is filed against the backend as
`mulle-aex-gl/BUGREPORT-gradient-lut-stale-texel.md`, with the reproducer, the
measurements above and a suggested fix.

## Verification status

- `demo/src/main-kitchen-sink.m` gradients panel now contains a 5 stop linear
  gradient and a 6 stop hard stop gradient next to the two color gradients and
  the gradient stroke. `mulle-sde craft` builds MulleCG, MulleCGNanovg,
  MulleCGNanovgGL and the demo, `kitchen-sink` runs headless and writes
  `demo/kitchen-sink.png`; the multi stop ramps, the hard stop banding and the
  untouched two color gradients were inspected in that image.
- `mulle-nanovg/demo/src/main-linux-gl-stops.c` now fills rounded rects, so it
  reaches the same corner fringe. It could not be run after that change: the
  demo project's full build fails to link freetype against png and zlib
  (`png_set_longjmp_fn`, `inflateEnd` undefined), a pre-existing dependency
  problem unrelated to gradients. The last image it produced, with plain rects,
  was clean.
- `test/10-first/gradient-stops.m` covers the Canvas side without a backend:
  stop sorting for out of order inserts, the accessors, `innerColor`/
  `outerColor` following the first and last stop, insertion order for
  coincident (hard stop) offsets and stop collection on radial and box paints.
  Run with `mulle-sde test run 10-first/gradient-stops.m`; expected output is
  in `gradient-stops.stdout`. The whole suite (`mulle-sde test run`) is three
  tests of which one fails: `10-first/noleak`, with "The runtime has no string
  class loaded, so the %@ format is invalid". That is unrelated to gradients
  and failed before this work.
- Every mulle-sde project has its own cache, kitchen, stash and dependency
  directory, and it only rebuilds a dependency when told to. `demo` and `test`
  are separate projects (`var/cache/sde/demo-ead40665` and
  `var/cache/sde/MulleGraphicsCanvas-test-253cf382`), so a dependency rebuilt
  in one is still the old one in the other. Rebuild one dependency with
  `mulle-sde craft -q <name>`; rebuild a project with `mulle-sde clean all` or,
  in the test project, `mulle-sde test clean all` then `mulle-sde test craft`.
  A plain `mulle-sde clean` inside `test/` is refused with "Use mulle-sde test
  clean instead".
- The nanovg header is installed as a *copy* by MulleCG
  (`dependency/Debug/include/mulle-nanovg/nanovg_gl.h`), so after editing a
  nanovg header the chain to rebuild is MulleCG, then MulleCGNanovg and
  MulleCGNanovgGL, then the project. `-q` still respects the build system's
  timestamps: restoring a reverted file with `cp -p` keeps the old mtime and
  nothing recompiles, so `touch` the file before crafting.
- `CGContextSetFillLinearGradientStops` is a `static inline` in
  `CGContext+Drawing.h`, so looking for it in `nm` output is meaningless. Check
  the header, or `mulle-sde dependency source-dir <name>`. After the clean the
  test project's stash of MulleCG does contain the call
  (`src/CGGradient+CGPaintable.m`) and its `libMulleCG.so` comes from that
  rebuild.
- `_CGMultiColorGradient`'s new paintable path compiles but is not exercised
  at runtime by anything yet: the Canvas demo uses `MulleGraphicsCanvasPaint`,
  not `CGGradient`. It needs a `MulleGraphics`/`MulleUI` draw or a MulleCG test
  before it can be called verified.
- `mulle-sde check`/`craft` in `mulle-nanovg` itself can still fail in
  sourcetree sync: the entry `src/stb_image_resize2.h` deletes the file and
  re-fetches `https://raw.githubusercontent.com/nothings/stb/master/stb_image_resize2.h`,
  which returns 404 on all URL variants (other stb files return 200). The file
  was restored from git; the sourcetree URL needs fixing before the next
  clean/sync of that project.
