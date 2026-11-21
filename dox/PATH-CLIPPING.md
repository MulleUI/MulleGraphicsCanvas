# Path clipping (mask texture)

Status: works on the nanovg GL backend, Canvas API and demo  \
Date: 2026-11-10  \
Components: `MulleGraphicsCanvas`, `MulleCG`, `MulleCGNanovg`, `mulle-nanovg` (GL backend)

## Summary

`MulleGraphicsCanvas` could only clip to an axis aligned rectangle
(`scissor:`, `intersectScissor:`, `resetScissor`). Arbitrary shapes are now
supported: the current path is filled into a viewport sized texture, with the
same anti aliasing as a fill, and every later draw multiplies its coverage by
that mask. The edge follows the shape anti alias setting, so a clip is smooth
or hard on demand.

| Requirement                    | State                                   |
| ------------------------------ | --------------------------------------- |
| Clip to any path               | supported (GL / GLES backend)           |
| Clip is state, save/restore    | supported                               |
| Clip with a transform applied  | supported (path is baked in device space) |
| Anti aliased clip edges        | supported, on/off per clip with `setShapeAntiAlias:` |
| Two clips in a row intersect   | not supported, the newer one replaces the older |
| Backends other than GL         | Cairo implements it; the others ignore the call |

## API

Canvas:

```objc
[canvas beginPath];
/* ... build any path ... */
[canvas clip];        // clip subsequent drawing to the path
[canvas clipPath:p];  // clip to a path that is not the current path
[canvas resetClip];   // remove the clip again
```

`clip` is `CGContextClip`, which calls the new `clip` entry of
`CGFunctionTable`. MulleCGNanovg maps it to `nvgClipPath`, `resetClip` to
`nvgResetClipPath`, MulleCGCairo maps them to `cairo_clip_preserve` and a clip
rebuild. Both are optional table entries, so backends that do not implement
them (Skia, the null backend) keep building and simply ignore the call.

JavaScript, through `MulleGraphicsCanvasJS` — the standard Canvas forms:

```js
ctx.clip();                         // current path
ctx.clip( "nonzero");               // explicit fill rule
ctx.clip( path2D);                  // shape stored in a Path2D
ctx.clip( path2D, "nonzero");
ctx.resetClip();
```

`clip(path)` goes to `clipPath:`, which clips to the stored path and leaves the
current path alone, so a `fill()` after it still paints what was built with
`moveTo`/`rect`/`arc`. `"evenodd"` is rejected with a `TypeError`, the same way
`fill("evenodd")` already is, rather than silently clipping with the wrong
rule.

## How it works

### mulle-nanovg

- `NVGscissor` gained `clipImage`. It rides along with the scissor because
  every draw already carries `&state->scissor`, so no renderer signature
  changed, and `nvgSave`/`nvgRestore` and `nvgReset` handle the clip for free
  (`nvgReset` memsets the state, so a frame starts unclipped).
- `nvgClipPath` flattens and analyzes the current path, expands it with the
  fringe width when anti aliasing is on (`w = 0` otherwise), allocates a
  viewport sized RGBA image and records the fill through the new optional
  backend hook `params.renderClipMask`. Without a fringe the mask holds hard
  coverage, so the image is created with `NVG_IMAGE_NEAREST`; a linear texture
  tap would put a soft edge back on a hard clip.
- The mask is created per clip and freed in `nvgEndFrame`, after the deferred
  draw calls have been flushed. A clip therefore survives `nvgSave` /
  `nvgRestore` but nothing outlives the frame.

### mulle-nanovg, GL backend

- `glnvg__renderClipMask` records a `GLNVG_CLIPMASK` call holding the path
  triangles, so it is dispatched in order inside `renderFlush`. Recording
  rather than drawing immediately matters: draws queued before the clip must
  land before it.
- `glnvg__clipMask` creates a temporary FBO on the mask texture and attaches a
  private `GL_STENCIL_INDEX8` renderbuffer of the same size, because the
  canvas framebuffer's stencil is not visible from another render target. It
  sets the viewport to the mask size, clears colour and stencil, and then calls
  `glnvg__fill` on the recorded call: the same code that fills shapes on
  screen. The fan triangles go into the stencil with `INCR_WRAP`/`DECR_WRAP`,
  so holes and self intersections come out as non-zero winding instead of a
  convex hull skew. The fringe strip is drawn only where `stencil == 0` and
  carries the 1px coverage ramp, then a quad covers the interior. The call's
  blend is premultiplied source over, so the mask alpha ends up being the
  coverage of the path. Fringe and interior never cover the same pixel, which
  is what keeps plain compositing exact. Afterwards the previous framebuffer
  and viewport are restored and the renderbuffer and FBO are deleted.
- The fill shader samples the mask with a second sampler (`maskTex`, unit 1) at
  `vec2(fpos.x, 1 - fpos.y) * maskScale` and multiplies the final colour by it.
  `maskScale` is `1/view` and is uploaded once per flush. A 1x1 opaque image is
  bound when no clip is active, so the shader never needs a branch.
- No fragment uniform slot was added, the GLES2 uniform array stays at 11
  vec4s. The cost is one more sampler, which stays inside the GLES2 minimum of
  eight texture units (and 16 fragment uniform vectors).

### MulleCGCairo

- `clip` is `cairo_clip_preserve`, so the path stays fillable after the clip,
  the way `nvgClipPath` leaves it.
- Cairo's clip lives in the gstate and can not be taken back. Because the
  scissor functions and `reset` call `cairo_reset_clip`, `mulle_cairo_state`
  keeps a device space copy of every path clip (flattened, transformed with
  `cairo_user_to_device` at clip time) plus the current scissor rect, and
  rebuilds the clip whenever one of the two changes. A clip therefore survives
  `scissor:`, `intersectScissor:`, `resetScissor` and `resetClip`, and the two
  compose.
- The copies are reference counted: `save` takes a reference, `restore` drops
  it, so a clip made before a `save` outlives the `restore` and a clip made
  after it does not.
- Unlike the GL backend, Cairo intersects stacked clips (`clip` twice narrows
  to both), which is what the Canvas spec asks for.

### Hard and soft clip edges

`clip` uses the shape anti alias setting of the context, so no clip specific
switch was added:

```objc
[canvas save];
[canvas beginPath];
/* ... */
[canvas setShapeAntiAlias:NO];   // hard edge, leave it out for a smooth one
[canvas clip];
/* ... draw ... */
[canvas restore];                // the setting goes back with the state
```

It is on by default (`NVGstate.shapeAntiAlias` starts at 1, `cairo_set_antialias`
starts at `CAIRO_ANTIALIAS_DEFAULT`). The context wide `NVG_ANTIALIAS` create
flag stays a precondition: without it the mask was never expanded, so the edge
is hard no matter what `setShapeAntiAlias:` says. Cairo maps the same call to
`cairo_set_antialias( CAIRO_ANTIALIAS_NONE)`, which hardens its clip edge too.

## Limits and traps

- The mask lives in viewport pixels, in the same space as `fpos`. With a
  `devicePixelRatio` other than 1 the mask is allocated at the user space size,
  so clip edges gain one device pixel of stair stepping. A ratio aware mask
  size is a small follow up.
- Non-zero winding, the same rule `nvgFill` and `cairo_clip` use. A reversed
  inner subpath cuts a hole, two subpaths running the same way union. Even-odd
  is not available, so a self intersecting path fills its odd and even overlap
  alike.
- A second `clip` before `restore` replaces the first instead of intersecting
  it. `save` / `clip` / `draw` / `restore` nests correctly. Intersecting needs a
  multiply pass of the previous mask into the new one.
- A clip costs one full viewport RGBA texture (1280x800 = 4 MB), a one byte
  per pixel stencil renderbuffer for the duration of the mask fill, and one FBO
  bind per clip per frame. Fine for UI work, not something to do per draw.
- Only the GL backend implements the nanovg hook. `nanovg_rlgl.h`,
  `nanovg_vk.h` and the D3D11/Metal blobs leave `renderClipMask` NULL and
  silently draw unclipped.
- Cairo clips with anti aliased edges and in device space, so its clip edges are
  smooth and do not care about `devicePixelRatio`. Rebuilding a clip replays a
  flattened copy of the path, so a curved clip edge is tessellated once, at clip
  time.
- A fill that covers the whole viewport is not clipped, while a fill one pixel
  smaller in the same 160x120 canvas is. Something in the backend takes a
  full-target fast path that bypasses the mask sampler. Found through the JS
  bridge (`MulleUIVideoGenerator/test/290-canvas-clip-stops`), not yet fixed.
- Rebuild chain: `nanovg.h` / `nanovg_gl.h` are published to dependent projects
  as copies by MulleCG, and the copies keep their source timestamps. A
  `craft` of MulleCG can therefore consider the copy up to date. When a clip
  change has no effect, `mulle-sde clean all` in the demo project is the
  reliable way to push the header through (see "Verification status").

## Verification status

- `demo/src/main-kitchen-sink.m` has a `--clip` mode that renders
  `clip-demo.png`: the same gradient box twice, once plain and once clipped to
  a five point star (outer radius 125, inner 55, centre `840,360`). The
  unclipped box paints 111930 pixels, the clipped one 20195, which is exactly
  `5 * R * r * sin(36 deg) = 20205` minus the rounded rect borders. The star
  centre and the spike are gradient colours, the box corners and the concave
  notch between two spikes dump as background (`(14,27,46)` vs `(242,38,140)`).
- The regular kitchen sink frame carries the clip example inside the `paths`
  panel: a pacman (radius 34, mouth half angle 0.42 rad, opening to the right)
  filled with a three stop gradient and seven white stripes, all cut off at the
  pacman edge. The big yellow star above it stays, so the clip example is no
  longer a second star. To make room
  the `paths` panel grew to 268 points tall and the `transforms` panel shrank to
  168, with its `setTransform` square moved to the bottom row. The `--clip`
  frame is unaffected; in the default frame the differing pixels are confined to
  the `paths` and `transforms` panels (`kitchen-sink.png`).
- Anti aliasing: because the mask is filled by `glnvg__fill`, the clip edge
  carries the usual 1px coverage ramp. A vertical scanline through the pacman's
  top edge in `kitchen-sink.png` (x 952, y 245..252) reads `#101623` → `#5592FB`
  → `#5893FF`, that is background, partial coverage, fill. The hard edged mask
  it replaced stepped straight from background to fill (`#0D1320` → `#6980FF`
  on the star it was measured with). A full frame comparison of the hard edged
  and the anti aliased build differs in 287 pixels, all of them on the clip rim,
  so the clipped stripes, the panel borders and the other panels are untouched.
  Two runs of the same binary are byte identical.
- Hard edges: `--clip-hard` renders the same frame with `setShapeAntiAlias:NO`
  before the clip (`clip-hard-demo.png`). A cross section through the star's top
  point (y 235, x 830..850) reads `#0F1D30` … `#213854` `#223855` … `#0F1D30` in
  the soft frame, the two partial pixels of the tip, and `#0F1D30` throughout in
  the hard frame, where the tip pixel falls below the threshold and vanishes.
  At 6x the soft edge is a colour ramp, the hard edge is stair steps. The two
  frames differ in 2319 pixels, 731 of them inside the clipped box, the changed
  label included.
- JS bridge: all standard forms are wired in `MulleGraphicsCanvasJS`, `clip()`
  and `clip(fillRule)` to `clip`, `clip(path)` and `clip(path, fillRule)` to
  `clipPath:`. `MulleUIVideoGenerator/test/290-canvas-clip-stops` pins a clipped
  fill, `clip(path)` followed by `fill()` (proving the current path survived),
  `clip("nonzero")`, `clip("evenodd")` raising, `resetClip` without a restore,
  and a three stop gradient drawn through a clip. Pixels verified, not just the
  calls.
- Cairo: `MulleCGCairo/test/25-clip/clip.m` clips a diamond and fills it
  through the preserved path, then narrows it with `scissor:`, restores it,
  and drops it with `resetClip`. `32,32`, `32,12` and `32,52` read as the fill
  colour, `10,10` stays background, the scissored half changes colour while the
  other half keeps it, and after `restore` and after `resetClip` the whole
  canvas takes the next fill. `clip: OK`.
- Not verified: `devicePixelRatio != 1` and nested clips on GL, for the reasons
  listed above.
